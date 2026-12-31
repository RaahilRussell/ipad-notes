import Foundation

/// LaTeX as a line of ordinary signs: `\frac{a}{b}` is a/b, and `x^2` is x².
/// Nil for what a line cannot show, such as a matrix. Then the LaTeX itself is kept.
public enum PlainMath {
    public static func text(_ latex: String) -> String? {
        var r = Reader(latex[...])
        guard let s = r.row(until: nil) else { return nil }
        return s.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
    }

    private struct Reader {
        var rest: Substring, depth = 0
        init(_ s: Substring) { rest = s }

        mutating func row(until end: Character?) -> String? {
            depth += 1
            defer { depth -= 1 }
            guard depth < 40 else { return nil }
            // `out` is what comes after the last fraction, which waits in `bar` until it is known if it needs brackets.
            var front = "", bar: String?, out = ""
            func whole(_ next: Character?) -> String { front + (bar.map { beside($0, front.last { $0 != " " }, next) } ?? "") + out }
            while let c = rest.first {
                if c == end { rest.removeFirst(); return whole(out.first { $0 != " " }) }
                if c == "\\", ["\\frac", "\\dfrac", "\\tfrac"].contains(where: rest.hasPrefix) {
                    guard let g = command() else { return nil }
                    (front, bar, out) = (whole(out.first { $0 != " " } ?? "("), g, "")
                    continue
                }
                switch c {
                case "}", "&": return nil
                case "{": rest.removeFirst(); guard let g = row(until: "}") else { return nil }; out += g
                case "^", "_":
                    rest.removeFirst()
                    guard let g = argument() else { return nil }
                    out += c == "^" ? raised(g) : lowered(g)
                case "~": rest.removeFirst(); out += " "
                case "\\": guard let g = command() else { return nil }; out += g
                case "=", "+", "<", ">": rest.removeFirst(); out += " \(c) "
                case "-": rest.removeFirst(); out += isAfterValue(out.allSatisfy { $0 == " " } ? bar ?? front : out) ? " − " : "−"
                case "'": rest.removeFirst(); out += "′"
                default: out.append(rest.removeFirst())
                }
            }
            return end == nil ? whole(out.first { $0 != " " }) : nil
        }
        /// ½x is (1/2)x, because 1/2x looks like 1/(2x). 2½ is 2 1/2.
        private func beside(_ f: String, _ l: Character?, _ n: Character?) -> String {
            let after = n.map { $0.isLetter || $0.isNumber || "([{√∛∜∫∞^".contains($0) } ?? false
            if let l, l.isASCII, l.isNumber, !after, f.allSatisfy({ $0.isNumber || $0 == "/" }) { return " " + f }
            return after || l.map { $0.isLetter || $0.isNumber || ")]}!′∞".contains($0) } ?? false ? "(\(f))" : f
        }
        /// A minus between two values has room around it, and one in front of a number does not.
        private func isAfterValue(_ s: String) -> Bool {
            guard let l = s.last(where: { $0 != " " }) else { return false }
            return l.isLetter || l.isNumber || ")]|!′∞".contains(l)
        }
        private mutating func argument() -> String? {
            depth += 1
            defer { depth -= 1 }
            guard depth < 40 else { return nil }
            while rest.first == " " { rest.removeFirst() }
            guard let c = rest.first else { return nil }
            if c == "{" { rest.removeFirst(); return row(until: "}") }
            if c == "\\" { return command() }
            if c == "}" || c == "^" || c == "_" || c == "&" { return nil }
            rest.removeFirst()
            return c == "-" ? "−" : c == "'" ? "′" : String(c)
        }
        /// The words of `\text{…}`, as they are.
        private mutating func words() -> String? {
            while rest.first == " " { rest.removeFirst() }
            guard rest.first == "{", let end = rest.firstIndex(of: "}") else { return nil }
            let s = rest[rest.index(after: rest.startIndex)..<end]
            guard !s.contains("{"), !s.contains("\\") else { return nil }
            rest = rest[rest.index(after: end)...]
            return String(s)
        }
        private mutating func command() -> String? {
            rest.removeFirst()
            guard let f = rest.first else { return nil }
            guard f.isASCII, f.isLetter else {
                rest.removeFirst()
                switch f {
                case ",", ";", ":", " ": return " "
                case "!": return ""
                case "{", "}", "%", "$", "&", "#", "_": return String(f)
                case "|": return "‖"
                default: return nil      // also \\, a new line in a table
                }
            }
            let name = String(rest.prefix { $0.isASCII && $0.isLetter })
            rest = rest.dropFirst(name.count)
            if let s = signs[name] { return s }
            switch name {
            case "frac", "dfrac", "tfrac":
                guard let a = argument(), let b = argument() else { return nil }
                return grouped(a) + "/" + grouped(b)
            case "sqrt":
                var root = "√"
                if rest.first == "[" {
                    rest.removeFirst()
                    guard let n = row(until: "]") else { return nil }
                    root = n == "3" ? "∛" : n == "4" ? "∜" : raised(n) + "√"
                }
                guard let a = argument() else { return nil }
                return root + (a.count == 1 ? a : "(\(a))")
            case "text", "textbf", "textit", "mathrm", "operatorname", "textrm": return words()
            case "mathbf", "mathit", "mathbb", "mathcal", "boldsymbol", "bm": return argument()
            case "vec": return argument().map { $0.count == 1 ? $0 + "\u{20D7}" : "vec(\($0))" }
            case "hat": return argument().map { $0.count == 1 ? $0 + "\u{0302}" : "hat(\($0))" }
            case "bar", "overline": return argument().map { $0.count == 1 ? $0 + "\u{0304}" : "avg(\($0))" }
            case "dot": return argument().map { $0.count == 1 ? $0 + "\u{0307}" : "(\($0))′" }
            case "boxed": return argument()
            case "left", "right", "big", "Big", "bigg", "Bigg", "bigl", "bigr", "Bigl", "Bigr":
                if rest.first == "." { rest.removeFirst() }
                return ""
            case "sin", "cos", "tan", "sec", "csc", "cot", "arcsin", "arccos", "arctan", "sinh", "cosh", "tanh", "ln", "log", "exp", "lim", "max", "min", "det", "dim", "ker", "gcd":
                // A name needs a space before a letter, or "sin x" would be "sinx".
                let next = rest.drop { $0 == " " }.first
                return name + (next.map { $0.isLetter || $0.isNumber || $0 == "\\" } == true ? " " : "")
            default: return nil
            }
        }
        private func grouped(_ s: String) -> String {
            let t = s.trimmingCharacters(in: .whitespaces)
            return t.allSatisfy { $0.isLetter || $0.isNumber || ".′²³".contains($0) } ? t : "(\(t))"
        }
        private func raised(_ s: String) -> String { small(s, Self.high, "^") }
        private func lowered(_ s: String) -> String { small(s, Self.low, "_") }
        private func small(_ s: String, _ map: [Character: Character], _ sign: String) -> String {
            let t = s.filter { $0 != " " }, all = t.compactMap { map[$0] }
            if t == "°" || t == "∘" { return "°" }
            if t.allSatisfy({ $0 == "′" }) { return t }
            return all.count == t.count ? String(all) : sign + (t.count == 1 ? t : "(\(s.trimmingCharacters(in: .whitespaces)))")
        }
        private static let high = Dictionary(uniqueKeysWithValues: zip("0123456789+−=()nixyTabcdefghjklmoprstuvwz", "⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁼⁽⁾ⁿⁱˣʸᵀᵃᵇᶜᵈᵉᶠᵍʰʲᵏˡᵐᵒᵖʳˢᵗᵘᵛʷᶻ"))
        private static let low = Dictionary(uniqueKeysWithValues: zip("0123456789+−=()aeoxhklmnpstijruv", "₀₁₂₃₄₅₆₇₈₉₊₋₌₍₎ₐₑₒₓₕₖₗₘₙₚₛₜᵢⱼᵣᵤᵥ"))
    }

    private static let signs: [String: String] = [
        "alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "epsilon": "ε", "varepsilon": "ε", "zeta": "ζ", "eta": "η", "theta": "θ", "vartheta": "θ", "iota": "ι", "kappa": "κ",
        "lambda": "λ", "mu": "μ", "nu": "ν", "xi": "ξ", "pi": "π", "rho": "ρ", "sigma": "σ", "tau": "τ", "upsilon": "υ", "phi": "φ", "varphi": "φ", "chi": "χ", "psi": "ψ", "omega": "ω",
        "Gamma": "Γ", "Delta": "Δ", "Theta": "Θ", "Lambda": "Λ", "Xi": "Ξ", "Pi": "Π", "Sigma": "Σ", "Phi": "Φ", "Psi": "Ψ", "Omega": "Ω",
        "cdot": " · ", "times": " × ", "div": " ÷ ", "pm": " ± ", "mp": " ∓ ", "ast": " ∗ ", "circ": "∘", "degree": "°",
        "le": " ≤ ", "leq": " ≤ ", "ge": " ≥ ", "geq": " ≥ ", "ne": " ≠ ", "neq": " ≠ ", "approx": " ≈ ", "sim": " ~ ", "equiv": " ≡ ", "propto": " ∝ ", "ll": " ≪ ", "gg": " ≫ ",
        "to": " → ", "rightarrow": " → ", "leftarrow": " ← ", "Rightarrow": " ⇒ ", "implies": " ⇒ ", "iff": " ⇔ ", "Leftrightarrow": " ⇔ ", "leftrightarrow": " ↔ ", "mapsto": " ↦ ", "rightleftharpoons": " ⇌ ",
        "infty": "∞", "partial": "∂", "nabla": "∇", "sum": "Σ", "prod": "Π", "int": "∫", "iint": "∬", "oint": "∮", "in": " ∈ ", "notin": " ∉ ", "subset": " ⊂ ", "subseteq": " ⊆ ",
        "cup": " ∪ ", "cap": " ∩ ", "emptyset": "∅", "forall": "∀", "exists": "∃", "neg": "¬", "land": " ∧ ", "lor": " ∨ ", "therefore": " ∴ ", "because": " ∵ ", "perp": " ⊥ ", "parallel": " ∥ ", "angle": "∠",
        "ldots": "…", "cdots": "⋯", "dots": "…", "quad": "  ", "qquad": "  ", "hbar": "ℏ", "ell": "ℓ", "prime": "′", "langle": "⟨", "rangle": "⟩", "lvert": "|", "rvert": "|", "mid": " | ", "vert": "|",
        "displaystyle": "", "limits": "", "nolimits": "", "lbrace": "{", "rbrace": "}",
    ]
}
