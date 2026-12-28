import Testing
@testable import NotesCore

/// The answer to some LaTeX, as text.
private func solve(_ latex: String, _ above: String..., degrees: Bool = false) -> String {
    let known = InkJudge.names(above, degrees: degrees)
    do {
        let s = try LatexSource.read(LatexTokens.split(latex), known: known, degrees: degrees)
        switch NotebookMath.solve(above + [s.text], degrees: degrees).last! {
        case .answer(let q, _): return q.text()
        case .set(let n, let q): return n + " = " + q.text()
        case .function: return "graph"
        case .error(let e): return "error: " + e.message
        case .text, .empty: return "text"
        }
    } catch InkProblem.notUnderstood(let i) { return "not understood \(i)" }
    catch InkProblem.notSupported(_, let what) { return "not supported " + what }
    catch InkProblem.ambiguous(let i) { return "ambiguous \(i)" }
    catch { return "?" }
}

@Suite struct LatexSourceTests {
    /// T1. The model's own test sheet, with answers worked out by hand.
    @Test(arguments: [
        ("37+48=", "85"), ("125-67=", "58"), ("12\\cdot13=", "156"), ("6\\div3=", "2"), ("7\\times6-5=", "37"),
        ("0.5+2.25=", "2.75"), ("-8+3=", "−5"), ("(3+4)\\cdot(5-2)=", "21"), ("2\\cdot(7-3)^{2}=", "32"),
        ("\\frac{3}{4}+\\frac{5}{6}=", "1.583333333"), ("\\frac{2}{3}\\cdot\\frac{9}{8}=", "0.75"), ("\\frac{\\frac{1}{2}}{\\frac{3}{4}}=", "0.6666666667"),
        ("1+\\frac{1}{1+\\frac{1}{2}}=", "1.666666667"), ("2^{10}=", "1024"), ("3^{2}+4^{2}=", "25"), ("10^{-3}=", "0.001"),
        ("\\sqrt{144}=", "12"), ("\\sqrt[3]{27}=", "3"), ("\\sqrt{9+16}=", "5"), ("5!=", "120"), ("15\\%\\cdot80=", "12"), ("|-7|+2=", "9"),
        ("\\sin(30^{\\circ})=", "0.5"), ("\\cos(\\pi)=", "−1"), ("\\tan(\\frac{\\pi}{4})=", "1"), ("\\ln(e^{2})=", "2"), ("\\log_{10}(1000)=", "3"),
        ("sin(30^{\\circ})=", "0.5"), ("cos(\\pi)=", "−1"), ("ln(e^{2})=", "2"), ("log_{10}(1000)=", "3"), ("sin30^{\\circ}+1=", "1.5"),
    ]) func theTestSheet(latex: String, expected: String) { #expect(solve(latex) == expected) }

    /// T2. Where the plain text would mean something else.
    @Test(arguments: [
        ("6\\div\\frac{1}{2}=", "12"), ("\\frac{1}{2}^{2}=", "0.25"), ("\\frac{1+2}{3}=", "1"), ("\\frac{1}{2}\\div4=", "0.125"), ("2\\cdot\\frac{1}{2}=", "1"),
        ("8-\\frac{4}{2}=", "6"), ("5^{2}\\%=", "0.25"), ("3^{2}!=", "362880"), ("3^{2}4^{2}=", "144"), ("2^{1+2}=", "8"), ("2^{\\frac{4}{2}}=", "4"),
        ("2e+3=", "8.436563657"), ("6\\div2\\pi=", "9.424777961"), ("\\sqrt{9}^{2}=", "9"), ("\\sqrt{4}\\sqrt{9}=", "6"), ("2\\sqrt{4}=", "4"), ("2|3-5|=", "4"), ("||-3|-5|=", "2"),
        ("\\frac{\\pi}{\\pi}=", "1"), ("\\sin\\frac{\\pi}{2}=", "1"), ("\\sin^{2}1+\\cos^{2}1=", "1"), ("\\left(1+2\\right)\\cdot3=", "9"), ("[1+2]3=", "9"), ("3x4=", "12"),
        ("1{,}200+5=", "1205"), ("1,200+5=", "1205"), ("1)5+5=", "10"), ("a)5+5=", "10"), ("\\arcsin(1)\\div\\pi=", "0.5"), ("\\frac12=", "0.5"),
    ]) func meaningIsKept(latex: String, expected: String) { #expect(solve(latex) == expected) }

    @Test func unitsAndNames() {
        #expect(solve("5m+3ft=") == "5.9144 m")
        #expect(solve("9.8\\frac{m}{s}\\cdot2s=") == "19.6 m")
        #expect(solve("100\\div9.8\\frac{m}{s}\\cdot1\\frac{m}{s}=") == "10.20408163")
        #expect(solve("5mtoft=") == "16.40419948 ft")
        #expect(solve("\\frac{1}{2}m+1m=") == "1.5 m")
        #expect(solve("5m^{2}+1m^{2}=") == "6 m^2")
        #expect(solve("x=5") == "x = 5")
        #expect(solve("v_{0}=3") == "v0 = 3")
        #expect(solve("v_{0}t=", "v0 = 3", "t = 2") == "6")
        #expect(solve("\\alpha=2") == "alpha = 2")
        #expect(solve("3\\alpha\\beta=", "alpha = 2", "beta = 5") == "30")
        #expect(solve("ab=", "a = 2", "b = 5") == "10")
        #expect(solve("x\\sin(0)+xy=", "x = 2", "y = 5") == "10")
        #expect(solve("\\sin\\pix=".replacingOccurrences(of: "pix", with: "pi x"), "x = 0.5") == "1")
        #expect(solve("sinx=", "x = 0") == "0")
        #expect(solve("sinx+1=") == "error: x has no value yet")
        #expect(solve("x^{2}3=", "x = 2") == "12")
        #expect(solve("y=3x+2") == "graph")
        #expect(solve("\\sin(30)=", degrees: true) == "0.5")
        #expect(solve("\\sin(30^{\\circ})=", degrees: true) == "0.5")
        // m is a unit here and a name there.
        #expect(solve("3m+1=", "m = 5").hasPrefix("error"))
    }

    /// T3. The number is the place of the token that was not understood.
    @Test(arguments: [
        ("2\\frac{1}{2}=", "ambiguous 1"), ("\\frac{1}{2}3=", "ambiguous 7"), ("\\sin\\frac{\\pi}{2}x=", "ambiguous 8"), ("\\sin^{-1}(1)=", "ambiguous 1"),
        ("5\\pm3=", "not understood 1"), ("5+\\heartsuit=", "not understood 2"), ("5+?=", "not understood 2"), ("5+<unk>=", "not understood 2"),
        ("\\frac{1}{}=", "not understood 0"), ("\\frac{}{2}=", "not understood 0"), ("\\frac{1}=", "not understood 4"), ("\\sqrt{4=", "not understood 3"),
        ("(5+5=", "not understood 4"), ("5+5)=", "not understood 3"), ("5+5]=", "not understood 3"), ("^{2}=", "not understood 0"), ("+^{2}=", "not understood 1"),
        ("5_{2}+1=", "not understood 1"), ("x_{y}+1=", "not understood 1"), ("30^{\\circ}+5=", "not supported °"), ("\\log_{2}(8)=", "not supported log"),
        ("6:3=", "not supported :"), ("\\sinh(1)=", "not supported sinh"), ("sinh(1)=", "not supported sinh"), ("5+5", "not understood 2"), ("5=5=", "not understood 3"),
        ("2x+3=11", "not understood 0"), ("5+5=10", "not understood 0"), ("x^{2}=49", "not understood 1"), ("\\left.5+5=", "not understood 0"), ("5'=", "not understood 1"),
        ("", "not understood 0"), ("=", "not understood 0"), ("!=", "not understood 0"), ("{5}+1=", "not understood 0"), ("x^{2}^{3}=", "not understood 5"),
    ]) func whatIsNotKnownIsReported(latex: String, expected: String) { #expect(solve(latex) == expected) }

    @Test func aSignOrANameIsNotMixedUp() throws {
        // With a name x, 3x4 could be 3 × 4 or 3 × x × 4.
        #expect(solve("3x4=", "x = 2") == "ambiguous 1")
        #expect(solve("3\\times4=", "x = 2") == "12")
        #expect(solve("3x+4=", "x = 2") == "10")
        // cost is c × o × s × t, or cos of t.
        #expect(solve("cost=", "c = 1", "o = 1", "s = 1", "t = 1") == "ambiguous 0")
        #expect(try LatexSource.read(["c", "a", "t", "="]).hasWords)
        #expect(try !LatexSource.read(LatexTokens.split("5cm=")).hasWords)
    }

    @Test func columnRows() throws {
        func row(_ l: String) -> String { (try? LatexSource.columnRow(LatexTokens.split(l), known: ["x"])).map { String($0.sign ?? " ") + $0.value } ?? "-" }
        #expect(["12", "+34", "\\times5", "-1.5", "x", "3cm", "x3"].map(row) == [" 12", "+34", "*5", "-1.5", " x", " 3cm", "*3"])
        #expect(["", "+", "1+2", "cat", "?", "\\frac{1}{2}", "5="].map(row) == Array(repeating: "-", count: 7))
    }

    /// T4. Any run of tokens: no crash, and each token that means something is in the text.
    @Test func randomTokensNeverLoseOne() {
        let all = LatexTokens.split("0123456789+-..,()[]{}{}{}^_!|=xyzabesinco") + ["\\frac", "\\sqrt", "\\pi", "\\circ", "\\times", "\\cdot", "\\div", "\\sin", "\\log", "\\alpha", "\\%", "\\left", "\\right", "\\heartsuit", "<unk>", "\\min"]
        var r = SeededRandom(seed: 4), good = 0
        for _ in 0..<60_000 {
            let t = (0..<Int.random(in: 0...9, using: &r)).map { _ in all.randomElement(using: &r)! } + (Bool.random(using: &r) ? ["="] : [])
            guard let s = try? LatexSource.read(t, known: ["x", "y"]) else { continue }
            good += 1
            #expect(!t.contains("\\heartsuit") && !t.contains("<unk>"), "\(t)")
            // Take off what a list number is allowed to lose.
            var seen = t
            if let i = t.firstIndex(of: ")"), i <= 2, !t[..<i].contains("(") { seen.removeFirst(i + 1) }
            for d in "0123456789xyzab!" {
                let there = seen.filter { $0 == String(d) }.count, here = s.text.filter { $0 == d }.count
                // Degrees add 180, roots add 1/n or drop a 2, and functions have letters of their own.
                if !t.contains("\\circ"), !t.contains("\\sqrt"), !t.contains("\\min"), !t.contains("\\alpha"), !(d == "x" && here < there) { #expect(here >= there, "\(t) became \(s.text)") }
            }
        }
        #expect(good > 1000)
    }
}
