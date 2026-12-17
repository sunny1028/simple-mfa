import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { MfaAccount, MfaAccountInput } from '../model/MfaModels';
import {
  HarmonyEncryptedBackupEnvelope,
  parseEncryptedEnvelope,
  parsePlainJsonBackup,
  serializePlainJsonBackup
} from '../core/BackupSerializer';

const BACKUP_PBKDF2_ITERATIONS: number = 100000;
const BACKUP_KEY_SIZE_BYTES: number = 32;
const BACKUP_SALT_BYTES: number = 16;
const BACKUP_IV_BYTES: number = 12;
const BACKUP_AAD_STR: string = 'mfa-harmony-backup-v1';

function utf8ToBytes(text: string): Uint8Array {
  return new util.TextEncoder().encodeInto(text);
}

function bytesToUtf8(bytes: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(bytes);
}

function bytesToBase64(bytes: Uint8Array): string {
  return new util.Base64Helper().encodeToStringSync(bytes);
}

function base64ToBytes(b64: string): Uint8Array {
  return new util.Base64Helper().decodeSync(b64);
}

function concatBlobs(a: Uint8Array | null, b: Uint8Array | null): Uint8Array {
  const lenA: number = a ? a.length : 0;
  const lenB: number = b ? b.length : 0;
  const result: Uint8Array = new Uint8Array(lenA + lenB);
  if (a && lenA > 0) {
    result.set(a, 0);
  }
  if (b && lenB > 0) {
    result.set(b, lenA);
  }
  return result;
}

/**
 * Password-protected backup encryption/decryption using
 * PBKDF2-HMAC-SHA256 (100,000 iterations) + AES-256-GCM.
 */
export class BackupCryptoService {
  private static async deriveAes256Key(
    password: string,
    salt: Uint8Array,
    iterations: number
  ): Promise<cryptoFramework.SymKey> {
    const spec: cryptoFramework.PBKDF2Spec = {
      algName: 'PBKDF2',
      password: password,
      salt: salt,
      iterations: iterations,
      keySize: BACKUP_KEY_SIZE_BYTES
    };
    const kdf: cryptoFramework.Kdf = cryptoFramework.createKdf('PBKDF2|SHA256');
    const derivedBlob: cryptoFramework.DataBlob = await kdf.generateSecret(spec);
    const keyGen: cryptoFramework.SymKeyGenerator = cryptoFramework.createSymKeyGenerator('AES256');
    return await keyGen.convertKey(derivedBlob);
  }

  public static async createEncryptedBackup(accounts: MfaAccount[], password: string): Promise<string> {
    if (password.length < 4) {
      throw new Error('备份密码长度至少为 4 位');
    }

    const plainJson: string = serializePlainJsonBackup(accounts);
    const random: cryptoFramework.Random = cryptoFramework.createRandom();
    const salt: Uint8Array = random.generateRandomSync(BACKUP_SALT_BYTES).data;
    const iv: Uint8Array = random.generateRandomSync(BACKUP_IV_BYTES).data;
    const aadBytes: Uint8Array = utf8ToBytes(BACKUP_AAD_STR);

    const symKey: cryptoFramework.SymKey = await BackupCryptoService.deriveAes256Key(
      password,
      salt,
      BACKUP_PBKDF2_ITERATIONS
    );

    const gcmParams: cryptoFramework.GcmParamsSpec = {
      algName: 'GcmParamsSpec',
      iv: { data: iv },
      aad: { data: aadBytes },
      authTag: { data: new Uint8Array(16) }
    };

    const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher('AES256|GCM|PKCS7');
    await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, symKey, gcmParams);

    const plainBlob: cryptoFramework.DataBlob = { data: utf8ToBytes(plainJson) };
    const cipherTextBlob: cryptoFramework.DataBlob = await cipher.update(plainBlob);
    const authTagBlob: cryptoFramework.DataBlob = await cipher.doFinal(null);

    const envelope: HarmonyEncryptedBackupEnvelope = {
      format: 'mfa-harmony-backup',
      version: 1,
      encrypted: true,
      exportedAt: new Date().toISOString(),
      kdf: {
        algorithm: 'PBKDF2-HMAC-SHA256',
        iterations: BACKUP_PBKDF2_ITERATIONS,
        saltBase64: bytesToBase64(salt),
        keySize: BACKUP_KEY_SIZE_BYTES
      },
      cipher: {
        algorithm: 'AES-256-GCM',
        ivBase64: bytesToBase64(iv),
        authTagBase64: bytesToBase64(authTagBlob.data),
        aad: BACKUP_AAD_STR
      },
      payloadBase64: bytesToBase64(cipherTextBlob.data)
    };

    return JSON.stringify(envelope, null, 2);
  }

  public static async decryptEncryptedBackup(rawJson: string, password: string): Promise<MfaAccountInput[]> {
    if (password.length === 0) {
      throw new Error('请输入备份解密密码');
    }

    const envelope: HarmonyEncryptedBackupEnvelope = parseEncryptedEnvelope(rawJson);
    const salt: Uint8Array = base64ToBytes(envelope.kdf.saltBase64);
    const iv: Uint8Array = base64ToBytes(envelope.cipher.ivBase64);
    const authTag: Uint8Array = base64ToBytes(envelope.cipher.authTagBase64);
    const aadBytes: Uint8Array = utf8ToBytes(envelope.cipher.aad || BACKUP_AAD_STR);
    const cipherBytes: Uint8Array = base64ToBytes(envelope.payloadBase64);

    const symKey: cryptoFramework.SymKey = await BackupCryptoService.deriveAes256Key(
      password,
      salt,
      envelope.kdf.iterations || BACKUP_PBKDF2_ITERATIONS
    );

    const gcmParams: cryptoFramework.GcmParamsSpec = {
      algName: 'GcmParamsSpec',
      iv: { data: iv },
      aad: { data: aadBytes },
      authTag: { data: authTag }
    };

    try {
      const decoder: cryptoFramework.Cipher = cryptoFramework.createCipher('AES256|GCM|PKCS7');
      await decoder.init(cryptoFramework.CryptoMode.DECRYPT_MODE, symKey, gcmParams);
      const part1: cryptoFramework.DataBlob | null = await decoder.update({ data: cipherBytes });
      const part2: cryptoFramework.DataBlob | null = await decoder.doFinal(null);
      const plainBytes: Uint8Array = concatBlobs(
        part1 ? part1.data : null,
        part2 ? part2.data : null
      );
      const plainJson: string = bytesToUtf8(plainBytes);
      return parsePlainJsonBackup(plainJson);
    } catch (_err) {
      throw new Error('解密失败：备份密码错误或备份文件已损坏');
    }
  }
}
