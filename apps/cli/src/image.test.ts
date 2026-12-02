import { expect, test } from "bun:test"
import { inflateSync } from "node:zlib"

import { crop, encodePng, parseTga, scale } from "./image"

// A 3x2 TGA: (r, g, b) = (x * 10, y * 10, 7), as the game writes it (BGR, bottom-up unless flagged).
function tga({ rle = false, top = false, alpha = false } = {}) {
  const bpp = alpha ? 4 : 3
  const header = Buffer.alloc(18)
  header[2] = rle ? 10 : 2
  header.writeUInt16LE(3, 12)
  header.writeUInt16LE(2, 14)
  header[16] = bpp * 8
  header[17] = top ? 0x20 : 0
  const rows = top ? [0, 1] : [1, 0]
  const pixels: number[] = []
  for (const y of rows) {
    for (let x = 0; x < 3; x++) {
      pixels.push(7, y * 10, x * 10, ...(alpha ? [255] : []))
    }
  }
  if (!rle) {
    return Buffer.concat([header, Buffer.from(pixels)])
  }
  // One raw packet per row, plus a repeat packet to cover both kinds.
  const out: number[] = []
  for (let r = 0; r < 2; r++) {
    out.push(2, ...pixels.slice(r * 3 * bpp, (r + 1) * 3 * bpp))
  }
  return Buffer.concat([header, Buffer.from(out)])
}

const at = (img: ReturnType<typeof parseTga>, x: number, y: number) => [
  ...img.data.subarray((y * img.width + x) * 3, (y * img.width + x) * 3 + 3),
]

test("decodes TGA in every layout the client writes", () => {
  for (const opts of [
    {},
    { top: true },
    { rle: true },
    { alpha: true },
    { alpha: true, rle: true, top: true },
  ]) {
    const img = parseTga(tga(opts))
    expect([img.width, img.height]).toEqual([3, 2])
    expect(at(img, 0, 0)).toEqual([0, 0, 7])
    expect(at(img, 2, 1)).toEqual([20, 10, 7])
  }
})

test("RLE repeat packets fill runs", () => {
  const header = Buffer.alloc(18)
  header[2] = 10
  header.writeUInt16LE(4, 12)
  header.writeUInt16LE(1, 14)
  header[16] = 24
  const img = parseTga(Buffer.concat([header, Buffer.from([0x83, 3, 2, 1])]))
  expect([...img.data]).toEqual([1, 2, 3, 1, 2, 3, 1, 2, 3, 1, 2, 3])
})

test("refuses truncated or foreign files", () => {
  expect(() => parseTga(tga().subarray(0, 25))).toThrow("truncated")
  expect(() => parseTga(Buffer.alloc(5))).toThrow("TGA")
  const png = Buffer.alloc(18)
  png[2] = 1
  png[16] = 8
  expect(() => parseTga(png)).toThrow("unsupported")
})

test("crop and box downscale", () => {
  const img = parseTga(tga())
  const c = crop(img, { h: 1, w: 2, x: 1, y: 1 })
  expect([c.width, c.height, ...c.data]).toEqual([2, 1, 10, 10, 7, 20, 10, 7])
  const half = scale(
    {
      data: new Uint8Array([0, 0, 0, 100, 100, 100, 50, 50, 50, 250, 250, 250]),
      height: 2,
      width: 2,
    },
    0.5,
  )
  expect([half.width, half.height, ...half.data]).toEqual([1, 1, 100, 100, 100])
  expect(scale(img, 1)).toBe(img)
})

test("writes a PNG any reader takes", () => {
  const img = parseTga(tga())
  const png = encodePng(img)
  expect(
    [...png.subarray(1, 4)].map((c) => String.fromCharCode(c)).join(""),
  ).toBe("PNG")
  expect(png.readUInt32BE(16)).toBe(3)
  expect(png.readUInt32BE(20)).toBe(2)
  // Undo the Sub filter and compare the pixels.
  const idatLen = png.readUInt32BE(33)
  const raw = inflateSync(png.subarray(41, 41 + idatLen))
  const rows: number[] = []
  for (let y = 0; y < 2; y++) {
    const line = raw.subarray(y * 10, y * 10 + 10)
    expect(line[0]).toBe(1)
    for (let i = 0; i < 9; i++) {
      rows.push((line[i + 1]! + (i >= 3 ? rows.at(-3)! : 0)) & 0xff)
    }
  }
  expect(rows).toEqual([...img.data])
})
