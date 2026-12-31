import AppKit
import ImageIO

/// GIF로 적는다. 앞 그림에서 바뀐 부분만 담고, 색은 장면마다 255가지까지 고른다.
final class Gif {
    /// 그림 한 장에서 바뀐 네모. `runs`는 같은 색이 이어진 길이(위 32비트)와 그 색(아래 32비트)이다.
    private struct Part { let x: Int, y: Int, w: Int, h: Int, runs: [UInt64], scene: Int; var cs: Int }
    let w: Int, h: Int
    private var last: [UInt32] = [], parts: [Part] = [], shades = [255]
    init(_ w: Int, _ h: Int) { self.w = w; self.h = h }
    var seconds: Double { Double(parts.reduce(0) { $0 + $1.cs }) / 100 }
    var count: Int { parts.count }

    /// 여기부터는 색을 새로 고른다. 색이 많이 달라지는 곳에서 부른다. 색 수를 줄이면 파일이 작아진다.
    func cut(_ most: Int = 255) { shades.append(most) }

    /// 그림 한 장을 `cs`(100분의 1초) 동안 보여 준다. 앞 그림과 같으면 앞 그림을 더 오래 보여 준다.
    func add(_ p: UnsafePointer<UInt32>, _ cs: Int) {
        var top = 0, bottom = h - 1, a = 0, b = w - 1
        if last.isEmpty { last = Array(UnsafeBufferPointer(start: p, count: w * h)) }
        else {
            let same = last.withUnsafeBufferPointer { l -> Bool in
                let q = l.baseAddress!, row = w * 4
                while top < h, memcmp(p + top * w, q + top * w, row) == 0 { top += 1 }
                if top == h { return true }
                while memcmp(p + bottom * w, q + bottom * w, row) == 0 { bottom -= 1 }
                a = w; b = -1
                for y in top...bottom {
                    let r = y * w
                    var i = 0; while i < a, p[r + i] == q[r + i] { i += 1 }; a = min(a, i)
                    var j = w - 1; while j > b, p[r + j] == q[r + j] { j -= 1 }; b = max(b, j)
                }
                return false
            }
            if same { parts[parts.count - 1].cs += cs; return }
        }
        var runs: [UInt64] = [], color = p[top * w + a], n: UInt64 = 0
        for y in top...bottom { for x in a...b { let v = p[y * w + x]; if v == color { n += 1 } else { runs.append(n << 32 | UInt64(color)); color = v; n = 1 } } }
        runs.append(n << 32 | UInt64(color))
        last.withUnsafeMutableBufferPointer { l in for y in top...bottom { memcpy(l.baseAddress! + y * w + a, p + y * w + a, (b - a + 1) * 4) } }
        parts.append(Part(x: a, y: top, w: b - a + 1, h: bottom - top + 1, runs: runs, scene: shades.count - 1, cs: cs))
    }

    // MARK: 색 고르기

    private static func bin(_ v: UInt32) -> Int { (Int(v & 255) >> 2) << 12 | (Int(v >> 8 & 255) >> 2) << 6 | (Int(v >> 16 & 255) >> 2) }

    /// 많이 쓰인 색은 그대로 남기고, 나머지는 비슷한 것끼리 묶는다
    private func palette(_ parts: ArraySlice<Part>) -> (colors: [UInt32], lut: [UInt8]) {
        let size = 1 << 18, most = shades[parts.first!.scene], keep = most / 4
        var count = [Double](repeating: 0, count: size), sum = [SIMD3<Double>](repeating: .zero, count: size)
        for p in parts { for r in p.runs { let v = UInt32(truncatingIfNeeded: r), n = Double(r >> 32), k = Gif.bin(v); count[k] += n; sum[k] += SIMD3(Double(v & 255), Double(v >> 8 & 255), Double(v >> 16 & 255)) * n } }
        let used = (0..<size).filter { count[$0] > 0 }.sorted { count[$0] > count[$1] }
        let mean = used.reduce(into: [Int: SIMD3<Double>]()) { $0[$1] = sum[$1] / count[$1] }
        var colors = used.prefix(keep).map { mean[$0]! }
        struct Box { var bins: [Int], axis = 0, error = 0.0, mid = 0.0 }
        func box(_ bins: [Int]) -> Box {
            var b = Box(bins: bins), m = SIMD3<Double>.zero, t = 0.0
            for k in bins { let c = count[k].squareRoot(); m += mean[k]! * c; t += c }
            m /= t
            var e = SIMD3<Double>.zero
            for k in bins { let d = mean[k]! - m; e += d * d * count[k].squareRoot() }
            for a in 0..<3 where e[a] > b.error { b.axis = a; b.error = e[a]; b.mid = m[a] }
            return b
        }
        var boxes = used.count > keep ? [box(Array(used.dropFirst(keep)))] : []
        while boxes.count + colors.count < most, let i = boxes.indices.max(by: { boxes[$0].error < boxes[$1].error }), boxes[i].error > 0 {
            let b = boxes[i], low = b.bins.filter { mean[$0]![b.axis] <= b.mid }, high = b.bins.filter { mean[$0]![b.axis] > b.mid }
            if low.isEmpty || high.isEmpty { boxes[i].error = 0; continue }
            boxes[i] = box(low); boxes.append(box(high))
        }
        for b in boxes { var m = SIMD3<Double>.zero, t = 0.0; for k in b.bins { let c = count[k].squareRoot(); m += mean[k]! * c; t += c }; colors.append(m / t) }
        var lut = [UInt8](repeating: 0, count: size)
        for k in used {
            var best = 0, far = Double.infinity
            for (i, c) in colors.enumerated() { let d = c - mean[k]!, e = 2 * d.x * d.x + 4 * d.y * d.y + 3 * d.z * d.z; if e < far { far = e; best = i } }
            lut[k] = UInt8(best)
        }
        return (colors.map { UInt32($0.x.rounded()) | UInt32($0.y.rounded()) << 8 | UInt32($0.z.rounded()) << 16 }, lut)
    }

    // MARK: 파일로 적기

    private static func lzw(_ data: [UInt8]) -> [UInt8] {
        var out: [UInt8] = [], block: [UInt8] = [], bits: UInt32 = 0, held = 0, size = 9, next = 258, table = [Int16](repeating: -1, count: 4096 * 256)
        func byte(_ b: UInt8) { block.append(b); if block.count == 255 { out.append(255); out += block; block.removeAll(keepingCapacity: true) } }
        func emit(_ c: Int) { bits |= UInt32(c) << UInt32(held); held += size; while held >= 8 { byte(UInt8(bits & 255)); bits >>= 8; held -= 8 } }
        emit(256)
        var cur = Int(data[0])
        for k in data.dropFirst() {
            let key = cur << 8 | Int(k), t = table[key]
            if t >= 0 { cur = Int(t); continue }
            emit(cur)
            if next < 4096 { table[key] = Int16(next); if next == 1 << size { size += 1 }; next += 1 }
            else { emit(256); table.withUnsafeMutableBytes { _ = memset($0.baseAddress!, 0xFF, $0.count) }; next = 258; size = 9 }
            cur = Int(k)
        }
        emit(cur); emit(257)
        if held > 0 { byte(UInt8(bits & 255)) }
        if !block.isEmpty { out.append(UInt8(block.count)); out += block }
        return out + [0]
    }

    func write(_ url: URL) throws -> Int {
        var d = Data("GIF89a".utf8)
        func word(_ n: Int) { d.append(UInt8(n & 255)); d.append(UInt8(n >> 8 & 255)) }
        func table(_ c: [UInt32]) { for i in 0..<256 { let v = i < c.count ? c[i] : 0; d.append(contentsOf: [UInt8(v & 255), UInt8(v >> 8 & 255), UInt8(v >> 16 & 255)]) } }
        word(w); word(h); d.append(contentsOf: [0x70, 0, 0])
        d.append(contentsOf: [0x21, 0xFF, 11]); d.append(Data("NETSCAPE2.0".utf8)); d.append(contentsOf: [3, 1, 0, 0, 0])
        var shown = [UInt32](repeating: .max, count: w * h), i = 0             // 지금 화면에 보이는 색. 같은 점을 투명하게 비운 것과 다 채운 것 가운데 작은 쪽을 적는다.
        while i < parts.count {
            let end = parts[i...].firstIndex { $0.scene != parts[i].scene } ?? parts.count, (colors, lut) = palette(parts[i..<end])
            for from in stride(from: i, to: end, by: 24) {
                let some = parts[from..<min(end, from + 24)]
                let plain = some.map { p -> [[UInt8]] in
                    var idx = [UInt8](repeating: 255, count: p.w * p.h), full = idx, k = 0
                    for r in p.runs {
                        let c = lut[Gif.bin(UInt32(truncatingIfNeeded: r))], v = colors[Int(c)]
                        for _ in 0..<Int(r >> 32) { let at = (p.y + k / p.w) * w + p.x + k % p.w; full[k] = c; if shown[at] != v { shown[at] = v; idx[k] = c }; k += 1 }
                    }
                    return [idx, full]
                }
                var packed = [[UInt8]](repeating: [], count: some.count); let lock = NSLock()
                DispatchQueue.concurrentPerform(iterations: some.count) { n in let z = plain[n].map(Gif.lzw).min { $0.count < $1.count }!; lock.lock(); packed[n] = z; lock.unlock() }
                for (p, z) in zip(some, packed) {
                    d.append(contentsOf: [0x21, 0xF9, 4, 1 << 2 | 1]); word(p.cs); d.append(contentsOf: [255, 0])
                    d.append(0x2C); word(p.x); word(p.y); word(p.w); word(p.h); d.append(0x87); table(colors); d.append(8)
                    d.append(contentsOf: z)
                }
            }
            i = end
        }
        d.append(0x3B)
        try d.write(to: url)
        return d.count
    }

    // MARK: 확인

    /// 만든 파일을 macOS의 GIF 해석기로 다시 읽어서, 고르게 뽑은 장면이 원래 그림과 얼마나 다른지(0~255) 돌려준다. 뽑은 장면은 한 장에 모아 `sheet`에 둔다. `dump`에 적은 시각(초)의 장면은 따로 남긴다.
    func check(_ url: URL, sheet: URL, columns: Int, rows: Int, width: CGFloat, dump: [Double] = []) -> String {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(src) == parts.count else { return "읽을 수 없음" }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!, info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let cw = width, ch = width * CGFloat(h) / CGFloat(w), gap: CGFloat = 8
        let c = CGContext(data: nil, width: Int((cw + gap) * CGFloat(columns) + gap), height: Int((ch + gap) * CGFloat(rows) + gap), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(gray: 0.4, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height)); c.interpolationQuality = .high
        var starts: [Int] = [], t = 0; for p in parts { starts.append(t); t += p.cs }
        var truth = [UInt32](repeating: 0, count: w * h), done = 0, off = 0.0
        for i in 0..<columns * rows {
            let at = Int((Double(i) + 0.5) / Double(columns * rows) * Double(t)), k = starts.lastIndex { $0 <= at }!
            while done <= k { let p = parts[done]; var n = 0; for r in p.runs { for _ in 0..<Int(r >> 32) { truth[(p.y + n / p.w) * w + p.x + n % p.w] = UInt32(truncatingIfNeeded: r); n += 1 } }; done += 1 }
            guard let f = CGImageSourceCreateImageAtIndex(src, k, nil) else { return "\(k)번째 장면을 읽을 수 없음" }
            var got = [UInt32](repeating: 0, count: w * h)
            got.withUnsafeMutableBytes { m in CGContext(data: m.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: info)!.draw(f, in: CGRect(x: 0, y: 0, width: w, height: h)) }
            var e = 0; for (a, b) in zip(got, truth) where a != b { for s in [0, 8, 16] as [UInt32] { e += abs(Int(a >> s & 255) - Int(b >> s & 255)) } }
            off = max(off, Double(e) / Double(w * h * 3))
            c.draw(f, in: CGRect(x: gap + (cw + gap) * CGFloat(i % columns), y: CGFloat(c.height) - (ch + gap) * CGFloat(i / columns + 1), width: cw, height: ch))
        }
        func save(_ i: CGImage, _ u: URL) { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])!.write(to: u) }
        for s in dump { if let k = starts.lastIndex(where: { $0 <= Int((s * 100).rounded()) }), let f = CGImageSourceCreateImageAtIndex(src, k, nil) { save(f, sheet.deletingPathExtension().appendingPathExtension(String(format: "%05.2f.png", s))) } }
        save(c.makeImage()!, sheet)
        return "색 오차 \(String(format: "%.2f", off))"
    }
}
