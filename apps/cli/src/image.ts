// Just enough imaging for `wai dev shot`: decode the game's TGA screenshots, crop, downscale and
// write PNG. Kept in TypeScript so it works the same on every platform (macOS `sips` silently
// ignores some crop offsets at the image edge).
import { crc32, deflateSync } from "node:zlib"

// Top-down RGB, 3 bytes per pixel.
export interface Image {
  width: number
  height: number
  data: Uint8Array
}
export interface Rect {
  x: number
  y: number
  w: number
  h: number
}

// Uncompressed (2) and RLE (10) true-colour TGA, 24 or 32 bit, either origin.
export function parseTga(buf: Uint8Array): Image {
  if (buf.length < 18) {
    throw new Error("not a TGA file (too short)")
  }
  const view = new DataView(buf.buffer, buf.byteOffset, buf.byteLength)
  const type = buf[2]!
  const width = view.getUint16(12, true)
  const height = view.getUint16(14, true)
  const bpp = buf[16]! / 8
  const topOrigin = (buf[17]! & 0x20) !== 0
  if ((type !== 2 && type !== 10) || (bpp !== 3 && bpp !== 4)) {
    throw new Error(`unsupported TGA (type ${type}, ${bpp * 8} bit)`)
  }
  const count = width * height
  // Pixels in file order, BGR(A).
  let pixels: Uint8Array
  let pos = 18 + buf[0]!
  if (type === 2) {
    pixels = buf.subarray(pos, pos + count * bpp)
  } else {
    pixels = new Uint8Array(count * bpp)
    let out = 0
    while (out < pixels.length && pos < buf.length) {
      const header = buf[pos++]!
      const run = ((header & 0x7f) + 1) * bpp
      if (header & 0x80) {
        for (let i = 0; i < run; i += bpp) {
          pixels.set(buf.subarray(pos, pos + bpp), out + i)
        }
        pos += bpp
      } else {
        pixels.set(buf.subarray(pos, pos + run), out)
        pos += run
      }
      out += run
    }
  }
  if (pixels.length < count * bpp) {
    throw new Error("TGA is truncated (still being written?)")
  }
  const data = new Uint8Array(count * 3)
  for (let y = 0; y < height; y++) {
    const row = topOrigin ? y : height - 1 - y
    for (let x = 0; x < width; x++) {
      const i = (row * width + x) * bpp
      const o = (y * width + x) * 3
      data[o] = pixels[i + 2]!
      data[o + 1] = pixels[i + 1]!
      data[o + 2] = pixels[i]!
    }
  }
  return { data, height, width }
}

export function crop(img: Image, r: Rect): Image {
  const data = new Uint8Array(r.w * r.h * 3)
  for (let y = 0; y < r.h; y++) {
    const start = ((r.y + y) * img.width + r.x) * 3
    data.set(img.data.subarray(start, start + r.w * 3), y * r.w * 3)
  }
  return { data, height: r.h, width: r.w }
}

// Box-filter downscale (each output pixel averages the source pixels it covers): sharp enough for
// UI text, no ringing. Factors >= 1 return the image as is.
export function scale(img: Image, factor: number): Image {
  if (factor >= 1) {
    return img
  }
  const width = Math.max(1, Math.round(img.width * factor))
  const height = Math.max(1, Math.round(img.height * factor))
  const sx = img.width / width
  const sy = img.height / height
  const data = new Uint8Array(width * height * 3)
  for (let y = 0; y < height; y++) {
    const y0 = Math.floor(y * sy)
    const y1 = Math.max(y0 + 1, Math.floor((y + 1) * sy))
    for (let x = 0; x < width; x++) {
      const x0 = Math.floor(x * sx)
      const x1 = Math.max(x0 + 1, Math.floor((x + 1) * sx))
      let r = 0
      let g = 0
      let b = 0
      for (let yy = y0; yy < y1; yy++) {
        for (let xx = x0; xx < x1; xx++) {
          const i = (yy * img.width + xx) * 3
          r += img.data[i]!
          g += img.data[i + 1]!
          b += img.data[i + 2]!
        }
      }
      const n = (y1 - y0) * (x1 - x0)
      const o = (y * width + x) * 3
      data[o] = Math.round(r / n)
      data[o + 1] = Math.round(g / n)
      data[o + 2] = Math.round(b / n)
    }
  }
  return { data, height, width }
}

function chunk(type: string, body: Uint8Array) {
  const out = Buffer.alloc(12 + body.length)
  out.writeUInt32BE(body.length, 0)
  out.write(type, 4, "latin1")
  out.set(body, 8)
  out.writeUInt32BE(crc32(out.subarray(4, 8 + body.length)), 8 + body.length)
  return out
}

// 8-bit RGB PNG, every row with the Sub filter (cheap, and flat UI panels compress well with it).
export function encodePng(img: Image): Buffer {
  const stride = img.width * 3
  const raw = Buffer.alloc((stride + 1) * img.height)
  for (let y = 0; y < img.height; y++) {
    const row = y * (stride + 1)
    raw[row] = 1
    for (let i = 0; i < stride; i++) {
      const v = img.data[y * stride + i]!
      raw[row + 1 + i] =
        (v - (i >= 3 ? img.data[y * stride + i - 3]! : 0)) & 0xff
    }
  }
  const header = Buffer.alloc(13)
  header.writeUInt32BE(img.width, 0)
  header.writeUInt32BE(img.height, 4)
  header[8] = 8 // bit depth
  header[9] = 2 // truecolour
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk("IHDR", header),
    chunk("IDAT", deflateSync(raw, { level: 6 })),
    chunk("IEND", new Uint8Array()),
  ])
}
