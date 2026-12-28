import Foundation
import Testing
@testable import NotesCore

@Suite struct ScrubTests {
    private func found(_ s: String) -> [String] { NumberScrub.numbers(in: s).map { String(s[$0.range]) } }
    private func slid(_ s: String, at n: Int = 0, _ v: Double) -> String? { NumberScrub.replacing(NumberScrub.numbers(in: s)[n].range, in: s, with: v) }

    @Test func findsTheNumbersAPersonCanTouch() {
        #expect(found("x = 10") == ["10"])
        #expect(found("2+3.5×(1,200 − .5)=") == ["2", "3.5", "1,200", ".5"])
        #expect(found("v2 = 3x + 1.5E3 =") == ["3", "1.5E3"])
        #expect(found("log_2(8) =") == ["8"])
        #expect(found("log2 = 8") == ["8"])
        #expect(found("1.2.3 + 4 =") == ["4"])
        #expect(found("x² + 5²=") == ["5"])
        #expect(found("root(27,3) =") == ["27", "3"])
        #expect(found("nothing") == [])
        #expect(NumberScrub.numbers(in: "x = 1,200")[0].value == 1200)
    }
    @Test(arguments: [
        ("10", 1.0), ("5", 1), ("0", 1), ("99", 1), ("0.25", 0.01), ("3.5", 0.1), ("2.50", 0.01), (".5", 0.1), ("1500", 100), ("1,500", 100), ("100", 10), ("365", 1), ("1234", 1), ("1250", 10),
        ("200", 10), ("1000000", 100000), ("1.5E3", 100), ("2E-3", 0.001), ("5.", 1), ("9.81", 0.01), ("0.001", 0.001),
    ])
    func steps(text: String, step: Double) { #expect(abs(NumberScrub.numbers(in: text)[0].step / step - 1) < 1e-12, "\(text)") }

    @Test func replaces() {
        #expect(slid("x = 10", 11) == "x = 11")
        #expect(slid("2 + 0.25 =", at: 1, 0.25 + 0.01) == "2 + 0.26 =")
        #expect(slid("0.1", 0.1 + 0.2) == "0.3")
        #expect(slid("2.50 kg =", 2.6) == "2.60 kg =")
        #expect(slid("1,500 + 1=", 12600) == "12,600 + 1=")
        #expect(slid("1,500", 900) == "900")
        #expect(slid("1.5E3", 1600) == "1.6E3")
        #expect(slid("10", 10.25) == "10.25")
        #expect(slid("x = 1", -0.0) == "x = 0")
        #expect(slid("x = 1", .infinity) == nil)
        #expect(slid("x = 1", .nan) == nil)
        let s = "x = 123"
        #expect(NumberScrub.replacing(s.index(s.startIndex, offsetBy: 4)..<s.index(s.startIndex, offsetBy: 5), in: s, with: 3) == nil)
    }
    /// A minus sign must stay with its number.
    @Test func aNegativeNumberKeepsItsPlace() {
        #expect(slid("x = 3", -1) == "x = -1")
        #expect(slid("5 - 3 =", at: 1, -1) == "5 - -1 =")
        #expect(slid("3^2 =", -2) == "(-2)^2 =")
        #expect(slid("3² =", -2) == "(-2)² =")
        #expect(slid("3! =", -2) == "(-2)! =")
        #expect(slid("(1+2)3 =", at: 2, -1) == "(1+2)(-1) =")
        #expect(slid("2^10 =", at: 1, -1) == "2^-1 =")
        #expect(slid("20 C to F =", -5) == "-5 C to F =")
    }

    /// Random lines with one number swapped. The same line with the new value put in as a name gives the same answer.
    @Test(arguments: [11, 12, 13] as [UInt64]) func aSwapMeansTheNewValue(seed: UInt64) {
        var rng = SeededRandom(seed: seed)
        func number() -> String {
            switch Int.random(in: 0..<5, using: &rng) {
            case 0: "\(Int.random(in: 0...20, using: &rng))"
            case 1: "\(Int.random(in: 1...9, using: &rng)),\(Int.random(in: 100...999, using: &rng))"
            case 2: "\(Int.random(in: 0...99, using: &rng)).\(Int.random(in: 0...99, using: &rng))"
            case 3: "\(Int.random(in: 1...9, using: &rng)).5E\(Int.random(in: 0...4, using: &rng))"
            default: "\(Int.random(in: 1...30, using: &rng))00"
            }
        }
        for _ in 0..<1500 {
            let count = Int.random(in: 1...5, using: &rng), hit = Int.random(in: 0..<count, using: &rng)
            var line = "", named = "", shape = 0
            for i in 0..<count {
                let op = i == 0 ? ["", "-", "("].randomElement(using: &rng)! : [" + ", "-", " × ", "/", "*"].randomElement(using: &rng)!
                if op == "(" { shape = 1 }
                let after = ["", "", "^2", "²", "%"].randomElement(using: &rng)!
                line += op + number() + after; named += op + (i == hit ? "(w)" : "#\(i)#") + after
            }
            if shape == 1 { line += ")"; named += ")" }
            line += " ="; named += " ="
            let numbers = NumberScrub.numbers(in: line)
            guard let place = numbers.indices.filter({ !["2"].contains(String(line[numbers[$0].range])) || !line[..<numbers[$0].range.lowerBound].hasSuffix("^") }).dropFirst(hit).first else { Issue.record("seed \(seed): \(line)"); return }
            let n = numbers[place], v = n.value + Double(Int.random(in: -40...40, using: &rng)) * n.step
            // Fill the other numbers in as they were.
            let real = numbers.indices.filter { !line[..<numbers[$0].range.lowerBound].hasSuffix("^") }
            for (i, k) in real.enumerated() { named = named.replacingOccurrences(of: "#\(i)#", with: line[numbers[k].range]) }
            guard let new = NumberScrub.replacing(n.range, in: line, with: v) else { Issue.record("seed \(seed): no swap in \(line)"); continue }
            let w = NumberText.format(v).replacingOccurrences(of: "−", with: "-")
            func answer(_ l: [String]) -> Double? { if case .answer(let q, _) = NotebookMath.solve(l).last! { q.value } else { nil } }
            let a = answer([new]), b = answer(["w = \(w)", named])
            #expect((a == nil) == (b == nil) && abs((a ?? 0) - (b ?? 0)) <= 1e-9 * max(1, abs(a ?? 0)), "seed \(seed): \(line) → \(new) or \(named) with \(w): \(String(describing: a)) \(String(describing: b))")
        }
    }
}
