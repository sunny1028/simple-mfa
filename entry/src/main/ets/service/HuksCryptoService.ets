import { huks } from '@kit.UniversalKeystoreKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { EncryptedBlobPayload } from '../model/MfaModels';

const VAULT_KEY_ALIAS: string = 'mfa_vault_master_key_v1';
const VAULT_AAD_STR: string = 'mfa-harmony-vault-v1';
const NONCE_LENGTH: number = 12;
const AE_TAG_LENGTH: number = 16;
const CHUNK_SIZE: number = 16384;

function concatUint8Arrays(chunks: Uint8Array[]): Uint8Array {
  let totalLen: number = 0;
  for (let i = 0; i < chunks.length; i++) {
    totalLen += chunks[i].length;
  }
  const merged: Uint8Array = new Uint8Array(totalLen);
  let offset: number = 0;
  for (let i = 0; i < chunks.length; i++) {
    merged.set(chunks[i], offset);
    offset += chunks[i].length;
  }
  return merged;
}

function utf8ToBytes(text: string): Uint8Array {
  const encoder: util.TextEncoder = new util.TextEncoder();
  return encoder.encodeInto(text);
}

function bytesToUtf8(bytes: Uint8Array): string {
  const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
  return decoder.decodeToString(bytes);
}

function bytesToBase64(bytes: Uint8Array): string {
  const helper: util.Base64Helper = new util.Base64Helper();
  return helper.encodeToStringSync(bytes);
}

function base64ToBytes(b64: string): Uint8Array {
  const helper: util.Base64Helper = new util.Base64Helper();
  return helper.decodeSync(b64);
}

/**
 * Hardware-backed local vault encryption using HarmonyOS Universal Keystore (HUKS)
 * with AES-256-GCM authenticated encryption.
 */
export class HuksCryptoService {
  private static async ensureKeyExists(): Promise<void> {
    const emptyOptions: huks.HuksOptions = {
      properties: []
    };
    let exists: boolean = false;
    try {
      exists = await huks.hasKeyItem(VAULT_KEY_ALIAS, emptyOptions);
    } catch (_err) {
      exists = false;
    }

    if (exists) {
      return;
    }

    const genProperties: Array<huks.HuksParam> = [
      {
        tag: huks.HuksTag.HUKS_TAG_ALGORITHM,
        value: huks.HuksKeyAlg.HUKS_ALG_AES
      },
      {
        tag: huks.HuksTag.HUKS_TAG_KEY_SIZE,
        value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256
      },
      {
        tag: huks.HuksTag.HUKS_TAG_PURPOSE,
        value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT | huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT
      },
      {
        tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE,
        value: huks.HuksCipherMode.HUKS_MODE_GCM
      },
      {
        tag: huks.HuksTag.HUKS_TAG_PADDING,
        value: huks.HuksKeyPadding.HUKS_PADDING_NONE
      },
      {
        tag: huks.HuksTag.HUKS_TAG_DIGEST,
        value: huks.HuksKeyDigest.HUKS_DIGEST_NONE
      }
    ];

    const genOptions: huks.HuksOptions = {
      properties: genProperties
    };
    await huks.generateKeyItem(VAULT_KEY_ALIAS, genOptions);
  }

  public static async encryptText(plainText: string): Promise<string> {
    await HuksCryptoService.ensureKeyExists();

    const random: cryptoFramework.Random = cryptoFramework.createRandom();
    const nonceBlob: cryptoFramework.DataBlob = random.generateRandomSync(NONCE_LENGTH);
    const nonce: Uint8Array = nonceBlob.data;
    const aad: Uint8Array = utf8ToBytes(VAULT_AAD_STR);
    const plainBytes: Uint8Array = utf8ToBytes(plainText);

    const encProperties: Array<huks.HuksParam> = [
      {
        tag: huks.HuksTag.HUKS_TAG_ALGORITHM,
        value: huks.HuksKeyAlg.HUKS_ALG_AES
      },
      {
        tag: huks.HuksTag.HUKS_TAG_KEY_SIZE,
        value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256
      },
      {
        tag: huks.HuksTag.HUKS_TAG_PURPOSE,
        value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT
      },
      {
        tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE,
        value: huks.HuksCipherMode.HUKS_MODE_GCM
      },
      {
        tag: huks.HuksTag.HUKS_TAG_PADDING,
        value: huks.HuksKeyPadding.HUKS_PADDING_NONE
      },
      {
        tag: huks.HuksTag.HUKS_TAG_NONCE,
        value: nonce
      },
      {
        tag: huks.HuksTag.HUKS_TAG_ASSOCIATED_DATA,
        value: aad
      }
    ];

    const initOptions: huks.HuksOptions = {
      properties: encProperties
    };
    const initRes: huks.HuksSessionHandle = await huks.initSession(VAULT_KEY_ALIAS, initOptions);
    const handle: number = initRes.handle;

    const outputChunks: Uint8Array[] = [];
    try {
      let offset: number = 0;
      while (offset + CHUNK_SIZE < plainBytes.length) {
        const chunk: Uint8Array = plainBytes.slice(offset, offset + CHUNK_SIZE);
        const updRes: huks.HuksReturnResult = await huks.updateSession(handle, {
          properties: encProperties,
          inData: chunk
        });
        if (updRes.outData && updRes.outData.length > 0) {
          outputChunks.push(updRes.outData);
        }
        offset += CHUNK_SIZE;
      }

      const finalChunk: Uint8Array = plainBytes.slice(offset);
      const finRes: huks.HuksReturnResult = await huks.finishSession(handle, {
        properties: encProperties,
        inData: finalChunk
      });
      if (finRes.outData && finRes.outData.length > 0) {
        outputChunks.push(finRes.outData);
      }
    } catch (err) {
      try {
        await huks.abortSession(handle, { properties: encProperties });
      } catch (_abortErr) {
        // Ignore abort cleanup error
      }
      throw new Error(`HUKS 加密失败: ${String(err)}`);
    }

    const fullCipherWithTag: Uint8Array = concatUint8Arrays(outputChunks);
    if (fullCipherWithTag.length < AE_TAG_LENGTH) {
      throw new Error('HUKS AES-GCM 加密输出长度异常');
    }

    const cipherText: Uint8Array = fullCipherWithTag.slice(0, fullCipherWithTag.length - AE_TAG_LENGTH);
    const authTag: Uint8Array = fullCipherWithTag.slice(fullCipherWithTag.length - AE_TAG_LENGTH);

    const payload: EncryptedBlobPayload = {
      version: 1,
      ivBase64: bytesToBase64(nonce),
      cipherTextBase64: bytesToBase64(cipherText),
      authTagBase64: bytesToBase64(authTag)
    };
    return JSON.stringify(payload);
  }

  public static async decryptText(serializedPayload: string): Promise<string> {
    await HuksCryptoService.ensureKeyExists();

    const payload: EncryptedBlobPayload = JSON.parse(serializedPayload) as EncryptedBlobPayload;
    const nonce: Uint8Array = base64ToBytes(payload.ivBase64);
    const cipherText: Uint8Array = base64ToBytes(payload.cipherTextBase64);
    const authTag: Uint8Array = base64ToBytes(payload.authTagBase64);
    const aad: Uint8Array = utf8ToBytes(VAULT_AAD_STR);

    const decProperties: Array<huks.HuksParam> = [
      {
        tag: huks.HuksTag.HUKS_TAG_ALGORITHM,
        value: huks.HuksKeyAlg.HUKS_ALG_AES
      },
      {
        tag: huks.HuksTag.HUKS_TAG_KEY_SIZE,
        value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256
      },
      {
        tag: huks.HuksTag.HUKS_TAG_PURPOSE,
        value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT
      },
      {
        tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE,
        value: huks.HuksCipherMode.HUKS_MODE_GCM
      },
      {
        tag: huks.HuksTag.HUKS_TAG_PADDING,
        value: huks.HuksKeyPadding.HUKS_PADDING_NONE
      },
      {
        tag: huks.HuksTag.HUKS_TAG_NONCE,
        value: nonce
      },
      {
        tag: huks.HuksTag.HUKS_TAG_ASSOCIATED_DATA,
        value: aad
      },
      {
        tag: huks.HuksTag.HUKS_TAG_AE_TAG,
        value: authTag
      }
    ];

    const initRes: huks.HuksSessionHandle = await huks.initSession(VAULT_KEY_ALIAS, {
      properties: decProperties
    });
    const handle: number = initRes.handle;

    const outputChunks: Uint8Array[] = [];
    try {
      let offset: number = 0;
      while (offset + CHUNK_SIZE < cipherText.length) {
        const chunk: Uint8Array = cipherText.slice(offset, offset + CHUNK_SIZE);
        const updRes: huks.HuksReturnResult = await huks.updateSession(handle, {
          properties: decProperties,
          inData: chunk
        });
        if (updRes.outData && updRes.outData.length > 0) {
          outputChunks.push(updRes.outData);
        }
        offset += CHUNK_SIZE;
      }

      const finalChunk: Uint8Array = cipherText.slice(offset);
      const finRes: huks.HuksReturnResult = await huks.finishSession(handle, {
        properties: decProperties,
        inData: finalChunk
      });
      if (finRes.outData && finRes.outData.length > 0) {
        outputChunks.push(finRes.outData);
      }
    } catch (err) {
      try {
        await huks.abortSession(handle, { properties: decProperties });
      } catch (_abortErr) {
        // Ignore abort cleanup error
      }
      throw new Error(`HUKS 解密失败: ${String(err)}`);
    }

    const plainBytes: Uint8Array = concatUint8Arrays(outputChunks);
    return bytesToUtf8(plainBytes);
  }
}
