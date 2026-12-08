import Foundation

/// Answers Sal gives right away, without waiting for the model, for the moments that matter most:
/// someone being pulled over, asking for their rights at a stop, or asking whether they can record.
/// They're written ahead of time from the bundled official text, so they're fast, warm, and
/// don't get the law wrong under pressure. They also work on phones that can't run the model.
enum StopBriefing {
    struct Answer {
        let text: String
        let citations: [LawCitation]
    }

    /// What kind of ready-made answer a question gets.
    enum Kind { case pulledOver, rights, recording }

    /// Which ready-made answer fits the question, if any. English only for now;
    /// other languages go to the model, which gets the same sources.
    static func kind(of question: String, state: USState) -> Kind? {
        guard state == .michigan else { return nil }
        let text = question.lowercased().replacingOccurrences(of: "’", with: "'")
        if text.firstMatch(of: happeningNow) != nil { return .pulledOver }
        if text.firstMatch(of: recordingQuestion) != nil { return .recording }
        if text.firstMatch(of: rightsQuestion) != nil { return .rights }
        return nil
    }

    /// A ready-made answer for the question, or nil to let the model answer it.
    /// `alreadyGiven` lists the kinds Sal already gave in this conversation; those get a short
    /// recap instead of the whole thing again. The wording rotates between visits so Sal
    /// doesn't recite the same script every time.
    static func answer(to question: String, state: USState, alreadyGiven: Set<Kind> = []) -> Answer? {
        guard let kind = kind(of: question, state: state) else { return nil }
        switch kind {
        case .pulledOver, .rights:
            let repeated = alreadyGiven.contains(.pulledOver) || alreadyGiven.contains(.rights)
            let text = repeated ? recap(happeningNow: kind == .pulledOver) : briefing(happeningNow: kind == .pulledOver)
            return Answer(text: text, citations: citations(briefingSources))
        case .recording:
            let text = alreadyGiven.contains(.recording) ? recordingRecap : recordingAnswer
            return Answer(text: text, citations: citations(recordingSources))
        }
    }

    // MARK: - Rights at a stop

    private static func pick(_ options: [String], _ key: String) -> String {
        options[SalMemory.shared.nextVariant(key, count: options.count)]
    }

    private static let nowOpenings = [
        "I’m with you. Pull over to the right when it’s safe, stay in the car, roll the window down, and keep your hands on the wheel. Here’s where you stand.",
        "Got it. Find a safe spot on the right, pull over, and stay put with the window down and your hands where the officer can see them. Here’s the quick rundown.",
        "Okay. Signal, ease over to the right when you can, then stay in the car with the window down and hands on the wheel. Here’s what you need to know."
    ]

    private static let generalOpenings = [
        "Here’s the short version. When you see lights behind you, pull over to the right when it’s safe, stay in the car, and keep your hands on the wheel.",
        "Quick rundown. Lights behind you means pull over to the right when it’s safe, stay in the car, and keep your hands where they can be seen.",
        "Here’s how it works. Pull over to the right once it’s safe, stay in your seat, and keep your hands on the wheel."
    ]

    private static let nowClosings = [
        "I’m listening if anything comes up.",
        "Ask me anything while you wait.",
        "I’m right here if you need me."
    ]

    private static let generalClosings = [
        "Want me to dig into any of these?",
        "Which part do you want more on?",
        "Happy to go deeper on any of that."
    ]

    private static func briefing(happeningNow: Bool) -> String {
        let opening = happeningNow ? pick(nowOpenings, "briefing.now.open") : pick(generalOpenings, "briefing.general.open")
        let closing = happeningNow ? pick(nowClosings, "briefing.now.close") : pick(generalClosings, "briefing.general.close")
        return """
            \(opening) \
            When the officer asks, you do have to show your license, registration, and proof of insurance. \
            Past that, you have the right to stay quiet. You can just say, “I’d rather not answer questions.” \
            You don’t have to agree to a search of your car. Just say, “I don’t consent to searches,” \
            but never physically resist. \
            You also have the right to film the stop. If the officer tells you to stay back or keep your hands still, \
            do what they say and keep recording. \
            If you’re carrying a pistol with a license, Michigan law says to tell the officer right away. \
            And if something feels wrong, don’t argue at the roadside. You can take it up with a supervisor or in court later. \
            \(closing)
            """
    }

    /// The same rights in a few words, for when Sal has already gone through them in this chat.
    private static func recap(happeningNow: Bool) -> String {
        let recaps = [
            "Quick recap. License, registration, and insurance when they ask. Beyond that you can stay quiet, you can say no to a search, and you can keep filming as long as you follow orders to stay back.",
            "Short version: hand over your license, registration, and insurance. You don’t have to answer other questions or agree to a search, and you can record, just do what they say about distance.",
            "Same as before: show your papers when asked, then you’re allowed to stay quiet, turn down a search, and keep recording while following instructions."
        ]
        let recap = pick(recaps, "briefing.recap")
        return happeningNow ? recap + " " + pick(nowClosings, "briefing.now.close") : recap
    }

    /// The official sources behind the briefing, in the order the points come up.
    private static let briefingSources = [
        "msp-traffic-stop",      // pull over, stay in the car, hands visible, don't argue, supervisor
        "mcl-257-311",           // license
        "mcl-257-223",           // registration
        "mcl-257-328",           // proof of insurance
        "us-const-amend-5",      // right to stay silent
        "mcl-Article-I-17",
        "us-const-amend-4",      // searches
        "mcl-Article-I-11",
        "us-const-amend-1",      // filming police in public
        "mcl-750-81d",           // following lawful orders while filming (resisting or obstructing)
        "mcl-28-425f"            // telling the officer about a pistol
    ]

    // MARK: - Recording the police

    private static let recordingAnswer = """
        Yes, you can. You have the right to record police doing their job in public, and that includes \
        your own traffic stop. The First Amendment protects it, and Michigan courts have agreed, with one catch: \
        officers can set reasonable limits, like telling you to stay back or keep your hands where they can see them. \
        Follow those instructions and keep filming, because ignoring a lawful order can be charged as obstructing \
        an officer. Michigan’s eavesdropping law is about secretly recording private conversations, \
        so it doesn’t stop you from openly recording a stop you’re part of. \
        If you’re driving, wait until you’re stopped before you pick up your phone.
        """

    private static let recordingRecap =
        "Yes, you can keep recording. Just follow any order to stay back or keep your hands still, and don’t hold the phone while you’re driving."

    private static let recordingSources = [
        "us-const-amend-1",
        "mcl-750-81d",
        "mcl-750-539c",
        "mcl-750-539a",
        "mcl-257-602b"           // hands-free law: don't hold the phone while driving
    ]

    // MARK: - Matching

    private static func citations(_ ids: [String]) -> [LawCitation] {
        let documents = LawLibrary.shared.documents
        return ids.compactMap { id in
            documents.first { $0.id == id }.map {
                LawCitation(citation: $0.citation, title: $0.displayTitle, url: $0.url)
            }
        }
    }

    /// “I'm being pulled over”, “cops are behind me”, and the like.
    private static let happeningNow = /\b(?:i'?m|im|i am|we'?re|we are|getting|being|just got)\s+(?:being\s+|getting\s+)?(?:pulled over|stopped by (?:the )?(?:police|cops?|an? officer|a trooper))\b|\b(?:cops?|police|an? officer|a trooper|state police)\s+(?:is|are)\s+(?:pulling me over|behind me|pulling us over)\b|\bpolice lights behind me\b|\bpulling me over\b/

    /// “Can I film the police?”, “is it legal to record a traffic stop?”
    private static let recordingQuestion = /\b(?:record|film|video|videotape|tape|livestream)\w*\b.*\b(?:police|cops?|officers?|troopers?|traffic stop|the stop)\b|\b(?:police|cops?|officers?|troopers?|traffic stop)\b.*\b(?:record|film|videotap|livestream)\w*/

    /// A bare “what are my rights?”, or a rights question that mentions a stop.
    /// “What are my rights if I get a DUI?” goes to the model instead.
    private static let rightsQuestion = /^\W*(?:hey sal\W*)?(?:what are|tell me|know|remind me of)\s+my rights(?:\s+in michigan)?\W*$|\brights\b.*\b(?:traffic stop|pulled over|get stopped|police stop|stopped by (?:the )?police)\b|\b(?:traffic stop|pulled over)\b.*\brights\b/
}
