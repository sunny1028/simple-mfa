import { common } from '@kit.AbilityKit';
import { picker, fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';

/**
 * File import/export service using HarmonyOS DocumentViewPicker + fileIo.
 * No storage permissions are required because system pickers grant scoped URI access.
 */
export class BackupFileService {
  public static buildDefaultFileName(prefix: string, extension: string): string {
    const now: Date = new Date();
    const y: string = now.getFullYear().toString();
    const m: string = (now.getMonth() + 1).toString().padStart(2, '0');
    const d: string = now.getDate().toString().padStart(2, '0');
    const hh: string = now.getHours().toString().padStart(2, '0');
    const mm: string = now.getMinutes().toString().padStart(2, '0');
    const ss: string = now.getSeconds().toString().padStart(2, '0');
    return `${prefix}_${y}${m}${d}_${hh}${mm}${ss}.${extension}`;
  }

  public static async saveTextToDocument(
    context: common.Context,
    suggestedFileName: string,
    content: string
  ): Promise<string | null> {
    const saveOptions: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
    saveOptions.newFileNames = [suggestedFileName];

    const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
    const uris: Array<string> = await docPicker.save(saveOptions);
    if (!uris || uris.length === 0) {
      return null;
    }

    const targetUri: string = uris[0];
    const file: fileIo.File = fileIo.openSync(
      targetUri,
      fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
    );
    try {
      const encoded: Uint8Array = new util.TextEncoder().encodeInto(content);
      fileIo.writeSync(file.fd, encoded.buffer);
    } finally {
      fileIo.closeSync(file);
    }
    return targetUri;
  }

  public static async pickAndReadTextDocument(context: common.Context): Promise<string | null> {
    const selectOptions: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
    selectOptions.maxSelectNumber = 1;

    const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
    const uris: Array<string> = await docPicker.select(selectOptions);
    if (!uris || uris.length === 0) {
      return null;
    }

    const sourceUri: string = uris[0];
    const file: fileIo.File = fileIo.openSync(sourceUri, fileIo.OpenMode.READ_ONLY);
    try {
      const stat: fileIo.Stat = fileIo.statSync(file.fd);
      const size: number = stat.size;
      if (size <= 0) {
        return '';
      }
      if (size > 5 * 1024 * 1024) {
        throw new Error('备份文件过大（超过 5MB）');
      }
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      const bytesRead: number = fileIo.readSync(file.fd, buffer);
      const sliceBytes: Uint8Array = new Uint8Array(buffer, 0, bytesRead);
      return util.TextDecoder.create('utf-8').decodeToString(sliceBytes);
    } finally {
      fileIo.closeSync(file);
    }
  }
}
