/**
 * Controlla che una foto scelta dalla galleria sia uno scatto della fotocamera e non uno
 * screenshot o un'immagine scaricata (da internet, WhatsApp, social…).
 *
 * Il browser non permette di limitare le cartelle della galleria, quindi guardiamo il file: le
 * foto della fotocamera hanno nei metadati EXIF marca e modello del telefono o la data dello
 * scatto; screenshot (di solito PNG) e immagini scaricate non li hanno, o li hanno persi.
 * È un controllo del telefono del giocatore: chi vuole aggirarlo può, ma ferma gli errori e i
 * tentativi facili. Le foto scattate al momento dalla fotocamera dell'app non passano di qui.
 */

export type PhotoOrigin = { ok: true } | { ok: false; message: string };

const NOT_CAMERA =
  "Scegli una foto scattata con la fotocamera: screenshot e immagini scaricate non valgono.";

const SUSPICIOUS_NAME =
  /screenshot|screen_shot|screen-shot|schermata|istantanea|capture|download|whatsapp|wa\d{4}|telegram|instagram|facebook|fb_img|snapchat|tiktok|received_|ricevut/i;

export async function checkCameraPhoto(file: File): Promise<PhotoOrigin> {
  if (SUSPICIOUS_NAME.test(file.name)) return { ok: false, message: NOT_CAMERA };
  const type = file.type.toLowerCase();
  // HEIC/HEIF li produce solo la fotocamera (iPhone e alcuni Android)
  if (type === "image/heic" || type === "image/heif" || /\.(heic|heif)$/i.test(file.name)) {
    return { ok: true };
  }
  if (type && type !== "image/jpeg" && type !== "image/jpg") {
    return { ok: false, message: NOT_CAMERA };
  }
  try {
    const head = await file.slice(0, 256 * 1024).arrayBuffer();
    return hasCameraExif(new DataView(head)) ? { ok: true } : { ok: false, message: NOT_CAMERA };
  } catch {
    return { ok: false, message: NOT_CAMERA };
  }
}

/** true se il JPEG ha un blocco EXIF con marca, modello o data dello scatto. */
export function hasCameraExif(view: DataView): boolean {
  if (view.byteLength < 4 || view.getUint16(0) !== 0xffd8) return false;
  let offset = 2;
  while (offset + 4 <= view.byteLength) {
    const marker = view.getUint16(offset);
    if ((marker & 0xff00) !== 0xff00) return false;
    const size = view.getUint16(offset + 2);
    if (marker === 0xffe1 && offset + 10 <= view.byteLength) {
      // "Exif\0\0"
      if (view.getUint32(offset + 4) === 0x45786966 && view.getUint16(offset + 8) === 0) {
        return readTiff(view, offset + 10);
      }
    }
    if (marker === 0xffda) return false; // inizio dell'immagine: niente EXIF prima
    offset += 2 + size;
  }
  return false;
}

function readTiff(view: DataView, start: number): boolean {
  if (start + 8 > view.byteLength) return false;
  const order = view.getUint16(start);
  const little = order === 0x4949;
  if (!little && order !== 0x4d4d) return false;
  const u16 = (at: number) => view.getUint16(at, little);
  const u32 = (at: number) => view.getUint32(at, little);
  const tags = (ifd: number) => {
    const found = new Map<number, number>();
    if (ifd + 2 > view.byteLength) return found;
    const count = u16(ifd);
    for (let i = 0; i < count; i++) {
      const entry = ifd + 2 + i * 12;
      if (entry + 12 > view.byteLength) break;
      found.set(u16(entry), entry);
    }
    return found;
  };
  const ifd0 = tags(start + u32(start + 4));
  const MAKE = 0x010f;
  const MODEL = 0x0110;
  const EXIF_IFD = 0x8769;
  const DATE_ORIGINAL = 0x9003;
  if (ifd0.has(MAKE) || ifd0.has(MODEL)) return true;
  const pointer = ifd0.get(EXIF_IFD);
  if (pointer !== undefined) {
    const exif = tags(start + u32(pointer + 8));
    if (exif.has(DATE_ORIGINAL)) return true;
  }
  return false;
}
