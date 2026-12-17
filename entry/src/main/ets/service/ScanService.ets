import { common } from '@kit.AbilityKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { BusinessError } from '@kit.BasicServicesKit';

/**
 * Wrapper around HarmonyOS Scan Kit for scanning otpauth:// QR codes
 * via camera or picking a QR code image from the system album.
 */
export class ScanService {
  public static async scanQrCode(context: common.Context): Promise<string | null> {
    const options: scanBarcode.ScanOptions = {
      scanTypes: [scanCore.ScanType.QR_CODE],
      enableMultiMode: false,
      enableAlbum: true
    };

    try {
      const result: scanBarcode.ScanResult = await scanBarcode.startScanForResult(context, options);
      if (result && result.originalValue && result.originalValue.trim().length > 0) {
        return result.originalValue.trim();
      }
      return null;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      // 1000500002 is user cancel in ScanKit
      if (err.code === 1000500002) {
        return null;
      }
      throw new Error(`扫码失败 (${err.code}): ${err.message}`);
    }
  }
}
