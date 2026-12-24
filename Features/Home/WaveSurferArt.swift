import SwiftUI

/// Lê o `d` de um `<path>` SVG com comandos absolutos M, L, C e Z (os que o desenho do Android usa).
enum SVGPath {
    static func parse(_ d: String) -> Path {
        var path = Path()
        var command: Character = "M"
        var numbers: [CGFloat] = []
        var token = ""

        func flushNumber() {
            if let value = Double(token) { numbers.append(CGFloat(value)) }
            token = ""
            let needed = command == "C" ? 6 : 2
            guard numbers.count == needed else { return }
            switch command {
            case "M": path.move(to: CGPoint(x: numbers[0], y: numbers[1])); command = "L"
            case "L": path.addLine(to: CGPoint(x: numbers[0], y: numbers[1]))
            case "C":
                path.addCurve(to: CGPoint(x: numbers[4], y: numbers[5]), control1: CGPoint(x: numbers[0], y: numbers[1]),
                              control2: CGPoint(x: numbers[2], y: numbers[3]))
            default: break
            }
            numbers = []
        }

        for character in d {
            if character.isLetter {
                flushNumber()
                numbers = []
                if character == "Z" || character == "z" { path.closeSubpath() } else { command = character }
            } else if character == " " || character == "," || character == "\n" {
                if !token.isEmpty { flushNumber() }
            } else {
                token.append(character)
            }
        }
        if !token.isEmpty { flushNumber() }
        return path
    }
}

/// Onda do ícone de altura (port de `iconeOnda.js`): a crista sobe e desce com a altura do swell.
/// 0,5 m peito · 1 m cabeça · 1,5 m acima da cabeça · 2 m onda alta; entre elas, interpola.
enum WaveShape {
    typealias Points = [(CGFloat, CGFloat)]
    static let heights: [Double] = [0.5, 1, 1.5, 2]
    static let baseY: CGFloat = 392

    private static let crests: [Points] = [
        [(28, 262), (74.3, 258.3), (120.5, 256.7), (166.8, 256.9), (213, 257.5), (259.3, 258.6), (305.5, 259.6), (351.8, 265.6), (398, 272.2)],
        [(28, 217.1), (74.3, 213.4), (120.5, 211.8), (166.8, 212), (213, 212.7), (259.3, 215.1), (305.5, 219), (351.8, 229.3), (398, 241.2)],
        [(28, 172.3), (74.3, 168.6), (120.5, 167), (166.8, 167.2), (213, 167.9), (259.3, 171.6), (305.5, 178.4), (351.8, 193), (398, 210.2)],
        [(28, 127.4), (74.3, 123.7), (120.5, 122.1), (166.8, 122.3), (213, 123.1), (259.3, 128.2), (305.5, 137.8), (351.8, 156.7), (398, 179.2)],
    ]
    private static let ribs: [[Points]] = [
        [[(139.8, 255.2), (101.9, 267.5), (72.7, 283.6), (51.6, 296.6), (39.7, 309)],
         [(205, 260.1), (168.9, 263.1), (129.2, 278), (98.1, 304.7), (83.2, 330.1)],
         [(267.7, 260.7), (211.8, 270.6), (170.2, 296), (146, 333.9), (142.9, 356.8)]],
        [[(139.8, 210.3), (101.9, 233.9), (72.7, 261.2), (51.6, 285.4), (39.7, 309)],
         [(205, 215.2), (168.9, 229.5), (129.2, 255.6), (98.1, 293.5), (83.2, 330.1)],
         [(267.7, 215.8), (211.8, 237), (170.2, 273.6), (146, 322.7), (142.9, 356.8)]],
        [[(139.8, 165.5), (101.9, 200.3), (72.7, 238.8), (51.6, 274.2), (39.7, 309)],
         [(205, 170.4), (168.9, 195.9), (129.2, 233.2), (98.1, 282.3), (83.2, 330.1)],
         [(267.7, 171), (211.8, 203.4), (170.2, 251.2), (146, 311.5), (142.9, 356.8)]],
        [[(139.8, 120.6), (101.9, 166.6), (72.7, 216.4), (51.6, 263), (39.7, 309)],
         [(205, 125.5), (168.9, 162.2), (129.2, 210.8), (98.1, 271.1), (83.2, 330.1)],
         [(267.7, 126.1), (211.8, 169.7), (170.2, 228.8), (146, 300.3), (142.9, 356.8)]],
    ]

    static let foam: [(path: Path, width: CGFloat, opacity: Double)] = [
        (SVGPath.parse("M 28 317.3 C 32 305.3, 48 306.3, 52 318.3 C 62 313.3, 72 316.1, 67 329.1 C 79 326.1, 88 323.8, 83 337.8 C 96 333.8, 107 334.4, 102 348.4 C 114 345.4, 123 348.2, 121 359.2 C 129 357.2, 136 351, 141 356"), 8, 1),
        (SVGPath.parse("M 38 345.8 C 46 335.8, 60 339.8, 63 350.8 C 74 346.8, 85 350.4, 84 362.4 C 96 359.4, 108 354, 118 363 C 132 365, 148 370, 166 374"), 8, 0.9),
        (SVGPath.parse("M 42 371 C 62 366, 78 373, 98 375 C 122 377, 152 382, 186 383"), 8, 0.85),
    ]

    /// Índice da forma de baixo e quanto misturar com a de cima (0–1).
    static func blend(for height: Double?) -> (index: Int, fraction: Double) {
        let h = min(max(height ?? 1, heights[0]), heights[heights.count - 1])
        let upper = heights.firstIndex { h <= $0 } ?? heights.count - 1
        guard upper > 0 else { return (0, 0) }
        return (upper - 1, (h - heights[upper - 1]) / (heights[upper] - heights[upper - 1]))
    }

    private static func mix(_ a: Points, _ b: Points, _ t: Double) -> [CGPoint] {
        let t = CGFloat(t)
        return zip(a, b).map { from, to in
            CGPoint(x: from.0 + (to.0 - from.0) * t, y: from.1 + (to.1 - from.1) * t)
        }
    }

    static func crest(height: Double?) -> [CGPoint] {
        let (i, t) = blend(for: height)
        return mix(crests[i], crests[i + 1], t)
    }

    static func ribLines(height: Double?) -> [[CGPoint]] {
        let (i, t) = blend(for: height)
        return zip(ribs[i], ribs[i + 1]).map { mix($0, $1, t) }
    }

    /// Curva suave (Catmull-Rom → Bézier) passando por todos os pontos.
    static func smooth(_ p: [CGPoint]) -> Path {
        var path = Path()
        guard let first = p.first else { return path }
        path.move(to: first)
        for i in 0..<(p.count - 1) {
            let p0 = i > 0 ? p[i - 1] : p[i], p1 = p[i], p2 = p[i + 1], p3 = i + 2 < p.count ? p[i + 2] : p2
            path.addCurve(to: p2, control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                          control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
        }
        return path
    }

    /// Água entre a crista e a base do ícone.
    static func body(height: Double?) -> Path {
        let points = crest(height: height)
        var path = smooth(points)
        path.addLine(to: CGPoint(x: points[points.count - 1].x, y: baseY))
        path.addLine(to: CGPoint(x: points[0].x, y: baseY))
        path.closeSubpath()
        return path
    }
}

/// Onda com o surfista, no mesmo sistema de coordenadas do desenho do Android (760×410, reduzido a 10%).
struct WaveSurferIcon: View {
    let height: Double?

    private static let surfer: [(path: Path, width: CGFloat)] = parts.map { (SVGPath.parse($0.0), $0.1) }

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 40, size.height / 32)
            context.translateBy(x: (size.width - 40 * scale) / 2, y: (size.height - 32 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: 1.5, y: -10.8)
            context.scaleBy(x: 0.1, y: 0.1)

            let line = Color(hex: 0x0C4A6E)
            let water = Color(hex: 0x5FB0E0)
            context.fill(WaveShape.body(height: height),
                         with: .linearGradient(Gradient(colors: [water, water.opacity(0)]), startPoint: CGPoint(x: 240, y: 0), endPoint: CGPoint(x: 398, y: 0)))
            context.stroke(WaveShape.smooth(WaveShape.crest(height: height)), with: .color(line), style: Self.style(9))
            for rib in WaveShape.ribLines(height: height) {
                context.stroke(WaveShape.smooth(rib), with: .color(line.opacity(0.9)), style: Self.style(6.5))
            }
            for foam in WaveShape.foam {
                context.stroke(foam.path, with: .color(.white.opacity(foam.opacity)), style: Self.style(foam.width))
            }
            for part in Self.surfer {
                context.fill(part.path, with: .color(Color(hex: 0x09090B)))
                context.stroke(part.path, with: .color(Color(hex: 0x3F3F46)), style: Self.style(part.width))
            }
        }
        .accessibilityHidden(true)
    }

    private static func style(_ width: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }

    /// Prancha, corpo e cabeça (gerados de `WeatherCard.jsx` + `surfistaFino.js`, nível 2).
    private static let parts: [(String, CGFloat)] = [
        ("M 136 341 C 158 338, 206 344, 255 356 C 282 363, 304 371, 307 376 C 309 380, 297 383, 276 382 C 236 381, 184 371, 145 356 C 136 352, 131 344, 136 341 Z", 4.9),
        ("M 173 344 C 178 343, 187 346, 192 350 C 194 352, 189 354, 183 353 C 176 352, 169 349, 168 346 C 168 344, 170 344, 173 344 Z", 3.5),
        ("M 213 356 C 220 356, 230 361, 235 365 C 237 367, 232 369, 224 368 C 216 367, 209 363, 208 360 C 208 357, 210 356, 213 356 Z", 3.5),
        ("M 183.0 315.7 L 182.2 315.7 L 181.2 316.5 L 181.0 317.5 L 181.3 318.3 L 183.8 321.2 L 189.5 326.2 L 190.5 328.0 L 190.7 330.2 L 190.0 331.7 L 184.3 336.7 L 181.8 339.8 L 180.8 342.3 L 180.8 344.0 L 181.3 344.7 L 182.3 344.7 L 195.0 338.3 L 200.7 333.7 L 201.8 331.5 L 201.7 329.7 L 199.5 327.2 L 195.7 324.2 Z", 4.9),
        ("M 237.2 267.0 L 229.5 265.8 L 223.3 266.0 L 218.8 266.7 L 211.2 268.8 L 201.5 273.5 L 194.0 279.0 L 188.0 285.0 L 183.8 291.0 L 180.8 298.2 L 180.2 302.2 L 180.2 305.3 L 180.7 308.0 L 182.2 311.8 L 185.7 315.8 L 190.3 318.8 L 204.7 324.8 L 217.0 329.2 L 218.7 330.0 L 220.2 331.5 L 221.0 333.8 L 220.7 336.8 L 214.3 351.0 L 214.3 352.0 L 215.5 351.8 L 219.0 349.3 L 223.0 345.3 L 225.8 341.8 L 229.2 336.5 L 232.2 330.3 L 233.0 327.8 L 233.0 325.3 L 231.2 321.7 L 227.3 318.2 L 224.0 316.2 L 211.5 310.3 L 205.7 307.2 L 202.5 304.3 L 202.2 302.8 L 202.5 302.0 L 203.8 301.0 L 209.5 299.5 L 218.8 296.2 L 227.7 292.0 L 231.8 289.5 L 233.2 289.3 L 234.7 290.3 L 238.3 301.8 L 240.5 306.8 L 244.3 313.5 L 249.8 319.2 L 250.3 322.0 L 255.0 325.8 L 265.7 333.0 L 266.3 332.8 L 266.0 331.2 L 263.2 325.3 L 259.3 319.3 L 255.2 313.8 L 250.8 306.8 L 250.2 306.7 L 249.5 307.3 L 248.3 306.0 L 246.7 300.8 L 245.0 293.3 L 242.7 272.0 L 240.8 268.8 Z", 4.9),
        ("M 232 278 C 231 284, 232 289, 234 293", 4.9),
        ("M 204 303 C 197 304, 190 303, 185 299", 3.5),
        ("M 218 329 C 222 329, 226 328, 229 326", 3.5),
        ("M 192 327 C 195 328, 198 329, 200 331", 3.5),
        ("M 271 329 C 277 332, 284 336, 287 341 C 288 343, 285 344, 281 342 C 278 340, 275 338, 273 337 C 275 340, 277 343, 275 344 C 273 344, 270 339, 267 334 Z", 3.5),
        ("M 241 266 C 242 257, 248 249, 257 249 C 266 249, 272 255, 272 264 C 272 269, 270 274, 267 278 C 264 281, 260 282, 256 280 C 252 278, 248 275, 245 273 Z", 3.5),
        ("M 242 265 C 241 255, 247 247, 257 247 C 265 247, 271 252, 272 259 C 269 257, 264 256, 259 258 C 255 260, 253 264, 252 268 C 249 268, 245 267, 242 265 Z", 3.5),
    ]
}
