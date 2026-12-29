/// Misspellings that are not another word, and what is meant. These can be corrected without asking.
public enum CommonMistakes {
    public static func fix(_ word: String) -> String? {
        guard let f = all[word.lowercased()] else { return nil }
        return word.first?.isUppercase == true ? f.prefix(1).uppercased() + f.dropFirst() : f
    }
    /// The right word if there can be little doubt: a common mistake, two letters swapped, or a letter doubled or not.
    /// `others` are other ways to read the same ink. If one is the right word, it may have been written well.
    public static func sure(_ word: String, guesses: [String], others: [String] = []) -> String? {
        func isRead(_ g: String) -> Bool { others.contains { $0.lowercased() == g.lowercased() } }
        if let f = fix(word) { return isRead(f) ? nil : f }
        // A capital may be a name.
        guard word.count > 4, word.first?.isLowercase == true else { return nil }
        let near = guesses.filter { distance(word, $0.lowercased()) == 1 }
        guard near.count == 1, let g = near.first, g.first == word.first, g.allSatisfy(\.isLowercase), !isRead(g), isSwapOrDouble(word, g) else { return nil }
        return g
    }
    static func isSwapOrDouble(_ a: String, _ b: String) -> Bool {
        if a.count == b.count { return a.sorted() == b.sorted() }
        let long = Array(a.count > b.count ? a : b), short = a.count > b.count ? b : a
        return long.indices.dropFirst().contains { i in
            guard long[i] == long[i - 1] else { return false }
            var x = long
            x.remove(at: i)
            return String(x) == short
        }
    }
    /// How many letters are added, left out, changed or swapped with the next one.
    public static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty || b.isEmpty { return max(a.count, b.count) }
        var d = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in 0...a.count { d[i][0] = i }
        for j in 0...b.count { d[0][j] = j }
        for i in 1...a.count {
            for j in 1...b.count {
                d[i][j] = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { d[i][j] = min(d[i][j], d[i - 2][j - 2] + 1) }
            }
        }
        return d[a.count][b.count]
    }

    static let all: [String: String] = {
        let list = """
        teh the, hte the, adn and, nad and, taht that, thta that, waht what, wich which, whcih which, wiht with, whit with, thier their, theri their, becuase because, becasue because, \
        beacuse because, becouse because, freind friend, freinds friends, recieve receive, recieved received, reciept receipt, beleive believe, beleived believed, belive believe, \
        acheive achieve, acheived achieved, seperate separate, seperately separately, definately definitely, definatly definitely, defiantely definitely, tommorow tomorrow, tommorrow tomorrow, \
        tomorow tomorrow, untill until, wierd weird, occured occurred, occuring occurring, occurence occurrence, goverment government, enviroment environment, necesary necessary, \
        neccessary necessary, neccesary necessary, accomodate accommodate, acommodate accommodate, adress address, adresses addresses, agressive aggressive, apparant apparent, arguement argument, \
        begining beginning, calender calendar, catagory category, cemetary cemetery, collegue colleague, comming coming, commitee committee, completly completely, concious conscious, \
        curiousity curiosity, decieve deceive, diffrent different, dissapear disappear, dissapoint disappoint, embarass embarrass, equiptment equipment, excelent excellent, existance existence, \
        experiance experience, familar familiar, finaly finally, foriegn foreign, fourty forty, foward forward, garantee guarantee, gaurd guard, grammer grammar, happend happened, harrass harass, \
        heigth height, hieght height, wieght weight, immediatly immediately, independant independent, intresting interesting, interupt interrupt, knowlege knowledge, lenght length, strenght strength, \
        liason liaison, libary library, lisence license, maintainance maintenance, manuever maneuver, medecine medicine, millenium millennium, mispell misspell, neighbour neighbour, \
        noticable noticeable, ocasion occasion, occassion occasion, oppurtunity opportunity, paralell parallel, parrallel parallel, peice piece, peices pieces, percieve perceive, persistant persistent, \
        posession possession, prefered preferred, privelege privilege, priviledge privilege, probaly probably, probly probably, pronounciation pronunciation, publically publicly, realy really, \
        recomend recommend, reccomend recommend, refered referred, relevent relevant, religous religious, rember remember, remeber remember, repitition repetition, resistence resistance, \
        restaraunt restaurant, rythm rhythm, rythym rhythm, scedule schedule, shedule schedule, sentance sentence, sieze seize, similiar similar, succesful successful, successfull successful, \
        sucessful successful, suprise surprise, surprize surprise, temperture temperature, tempature temperature, themselfs themselves, threshhold threshold, tounge tongue, truely truly, \
        usualy usually, vaccum vacuum, vegatable vegetable, writting writing, writen written, yeild yield, anwser answer, awnser answer, quesiton question, questoin question, equasion equation, \
        euqation equation, fucntion function, funtion function, varible variable, varaible variable, calulate calculate, calcualte calculate, probabilty probability, experment experiment, \
        hypothesys hypothesis, homwork homework, assignement assignment, assigment assignment, chaper chapter, exersise exercise, excercise exercise, explaination explanation, importent important, \
        improtant important, langauge language, langage language, proccess process, reasearch research, studing studying, thoery theory, togehter together, togather together, thougth thought, \
        throught through, wouldnt wouldn't, couldnt couldn't, shouldnt shouldn't, didnt didn't, doesnt doesn't, isnt isn't, wasnt wasn't, dosent doesn't
        """
        // Real words are left out, whatever they are often mistaken for.
        let real: Set<String> = ["whit", "neighbour"]
        return Dictionary(list.split(separator: ",").compactMap { p in
            let w = p.split(separator: " ").map(String.init)
            return w.count == 2 && !real.contains(w[0]) ? (w[0], w[1]) : nil
        }, uniquingKeysWith: { a, _ in a })
    }()
}
