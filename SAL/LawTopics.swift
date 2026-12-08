import Foundation
import Observation

/// One plain-language point about a topic, tied to the official text it comes from.
struct LawPoint: Identifiable, Hashable {
    let heading: String
    let summary: String
    /// The id of the source in LawLibrary.json. "About this law" opens its summary and official link.
    let lawID: String
    /// The subsection this point comes from, such as "MCL 257.627(8)". Kept as a record for whoever
    /// updates the summaries; the app no longer shows the passage text.
    let focus: String?

    var id: String { "\(heading)|\(lawID)" }

    init(_ heading: String, _ summary: String, law lawID: String, focus: String? = nil) {
        self.heading = heading
        self.summary = summary
        self.lawID = lawID
        self.focus = focus
    }

    var document: LawLibrary.Document? {
        LawLibrary.shared.documents.first { $0.id == lawID }
    }
}

/// A tile on the Laws page and the page of summaries it opens.
struct LawTopic: Identifiable, Hashable {
    let id: String
    let title: String
    let systemImage: String
    let blurb: String
    /// Handed to Sal in Chat when someone taps "Ask Sal about this".
    let question: String
    let points: [LawPoint]

    static func topic(id: String) -> LawTopic? {
        michigan.first { $0.id == id }
    }
}

// MARK: - Michigan

/// Written from the official text bundled in LawLibrary.json. Each point names the source it
/// summarizes, so keep the two in sync when the library is refreshed.
extension LawTopic {
    static let michigan: [LawTopic] = [
        LawTopic(
            id: "traffic-stops", title: "Traffic Stops", systemImage: "light.beacon.max",
            blurb: "What to do, and what you have to share, when you’re pulled over.",
            question: "What are my rights during a traffic stop in Michigan, and what do I have to provide?",
            points: [
                LawPoint("Pull over safely",
                         "When you see lights behind you, pull to the right side of the road as soon as it’s safe. Stay in your car, roll your window down, and keep your hands on the steering wheel where the officer can see them.",
                         law: "msp-traffic-stop"),
                LawPoint("Show your license",
                         "You have to carry your driver’s license whenever you drive and show it when a police officer asks.",
                         law: "mcl-257-311"),
                LawPoint("Your registration can be on your phone",
                         "You have to show your registration when asked. A paper copy, an electronic copy, or a photo of it on your phone all count. If you hand over your phone, the officer may only look at the registration, not anything else on it.",
                         law: "mcl-257-223", focus: "MCL 257.223(2)"),
                LawPoint("Show proof of insurance",
                         "You have to show proof of insurance when asked, and an electronic copy counts. If you had insurance but couldn’t show it, bring proof to the court before your appearance date and the court won’t charge a fine. This ticket never adds points.",
                         law: "mcl-257-328", focus: "MCL 257.328(3)"),
                LawPoint("You can ask why you were stopped",
                         "Michigan State Police say the officer should tell you why you were stopped. If they don’t, it’s okay to ask once you’ve handed over your license, registration, and insurance.",
                         law: "msp-traffic-stop"),
                LawPoint("You can stay quiet",
                         "Past your documents, you don’t have to answer questions like where you’re going or whether you’ve been drinking. You can say, “I’d rather not answer questions.” The Fifth Amendment protects you from being forced to incriminate yourself.",
                         law: "us-const-amend-5"),
                LawPoint("Never drive away",
                         "If an officer signals you to stop and you speed up, turn off your lights, or try to get away, that’s fleeing and eluding. Even the lowest degree is a felony with up to 2 years in prison.",
                         law: "mcl-750-479a", focus: "MCL 750.479a(2)"),
                LawPoint("Disagree later, not at the roadside",
                         "Don’t argue about a ticket during the stop. Court is the place to dispute it. If you feel an officer treated you unfairly, you can call their supervisor afterward.",
                         law: "msp-traffic-stop")
            ]),

        LawTopic(
            id: "vehicle-searches", title: "Vehicle Searches", systemImage: "magnifyingglass",
            blurb: "When police can search your car, and how to say no politely.",
            question: "When can police search my car in Michigan, and can I refuse?",
            points: [
                LawPoint("You’re protected from unreasonable searches",
                         "The Fourth Amendment protects you and your belongings from unreasonable searches and seizures. A search warrant needs probable cause and has to describe what will be searched.",
                         law: "us-const-amend-4"),
                LawPoint("You can say no",
                         "If an officer asks to search your car, you can calmly say, “I don’t consent to searches.” Don’t physically resist. If they search anyway, you can challenge it in court later.",
                         law: "us-const-amend-4"),
                LawPoint("When they don’t need your permission",
                         "Courts allow police to search a car without asking when they have a warrant, when they have probable cause to believe it holds evidence of a crime, or in some cases after an arrest. Saying no still matters, because it means you didn’t agree to the search.",
                         law: "us-const-amend-4"),
                LawPoint("Your phone’s data is protected",
                         "Michigan’s Constitution goes further than the federal one and names your electronic data and communications. Police need a warrant that describes them, based on probable cause.",
                         law: "mcl-Article-I-11"),
                LawPoint("A phone ticket isn’t a reason to search",
                         "Michigan’s hands-free law says an officer can’t search your car, you, or your passengers just because you were caught holding a phone.",
                         law: "mcl-257-602b", focus: "MCL 257.602b(9)"),
                LawPoint("Warrants come from a judge",
                         "A search warrant is issued by a judge or magistrate after an officer swears to the facts, and only if the judge finds probable cause.",
                         law: "mcl-780-651", focus: "MCL 780.651(1)")
            ]),

        LawTopic(
            id: "recording-police", title: "Recording Police", systemImage: "video.fill",
            blurb: "Your right to film a stop, and the limits officers can set.",
            question: "Can I record or film the police during a traffic stop in Michigan?",
            points: [
                LawPoint("You can film the police",
                         "You have the right to openly record police doing their job in public, including your own traffic stop. The First Amendment protects it, and Michigan courts have agreed.",
                         law: "us-const-amend-1"),
                LawPoint("Follow lawful orders while you film",
                         "Officers can set reasonable limits, like telling you to step back or keep your hands where they can see them. Follow those instructions and keep recording. Knowingly ignoring a lawful command can be charged as obstructing an officer, a felony.",
                         law: "mcl-750-81d", focus: "MCL 750.81d(7)"),
                LawPoint("The eavesdropping law is about private conversations",
                         "Michigan’s eavesdropping law makes it a crime to secretly record other people’s private conversations. A traffic stop on a public road isn’t a private place, and you’re part of the conversation.",
                         law: "mcl-750-539c"),
                LawPoint("What counts as private",
                         "The law defines a private place as somewhere you can reasonably expect to be safe from surveillance, and it doesn’t include places the public can get to.",
                         law: "mcl-750-539a", focus: "MCL 750.539a(1)"),
                LawPoint("Don’t pick up your phone while driving",
                         "Wait until you’re stopped to start recording by hand. A dash cam or a mounted phone that’s just recording video is allowed while you drive.",
                         law: "mcl-257-602b", focus: "MCL 257.602b(3)")
            ]),

        LawTopic(
            id: "speed-limits", title: "Speed Limits", systemImage: "gauge.with.dots.needle.67percent",
            blurb: "Default limits, work zones, and points for speeding.",
            question: "How do speed limits and speeding tickets work in Michigan?",
            points: [
                LawPoint("Drive at a safe speed",
                         "Even under the posted limit, you have to drive at a speed that’s reasonable for traffic, the road, and the weather, and that lets you stop within the distance you can see ahead.",
                         law: "mcl-257-627", focus: "MCL 257.627(1)"),
                LawPoint("Freeways: 70 mph unless posted",
                         "On freeways the limit is 70 mph unless a different limit is posted, and some stretches are posted at 75. The minimum is 55 mph.",
                         law: "mcl-257-627", focus: "MCL 257.627(8)"),
                LawPoint("Other highways: 55 mph",
                         "State and county highways without a posted limit are 55 mph. That includes gravel county roads unless they’re posted lower.",
                         law: "mcl-257-627", focus: "MCL 257.627(9)"),
                LawPoint("25 mph in neighborhoods and downtowns",
                         "Business districts, public parks, and residential subdivisions are generally 25 mph.",
                         law: "mcl-257-627", focus: "MCL 257.627(2)"),
                LawPoint("Work zones: 45 mph",
                         "Where a lane is closed for road work, the limit is 45 mph unless a different limit is posted for that zone. Speeding there adds extra points.",
                         law: "mcl-257-627", focus: "MCL 257.627(6)"),
                LawPoint("Points for speeding",
                         "Going 1 to 5 mph over adds 1 point to your record, 6 to 10 over adds 2, 11 to 15 over adds 3, and more than 15 over adds 4.",
                         law: "mcl-257-320a", focus: "MCL 257.320a(1)")
            ]),

        LawTopic(
            id: "signals", title: "Signals & Right of Way", systemImage: "arrow.triangle.turn.up.right.diamond",
            blurb: "Lights, turns, and making room for emergency vehicles.",
            question: "What are Michigan’s rules for traffic signals, turning on red, and right of way?",
            points: [
                LawPoint("A dark signal is a four-way stop",
                         "If a traffic light has lost power and there’s no officer or sign directing traffic, treat the intersection as a four-way stop.",
                         law: "msp-faq-how-do-i-treat-a-dark-traffic-signal-at-an-intersection"),
                LawPoint("Yellow means stop if you safely can",
                         "On a steady yellow, you have to stop before the intersection. If you can’t stop safely, you may go through carefully.",
                         law: "msp-faq-my-husband-just-got-a-ticket-for-running-a-yellow-light-how-"),
                LawPoint("Turning on red",
                         "After a full stop, you can turn right on red unless a sign says not to. You can turn left on red only onto a one-way street going your direction.",
                         law: "msp-faq-can-i-turn-left-on-a-red-light"),
                LawPoint("Flashing yellow arrow",
                         "A flashing yellow left-turn arrow means you may turn left after yielding to oncoming traffic. A steady green arrow means you can turn, and a steady red arrow means stop.",
                         law: "msp-faq-i-recently-encountered-a-new-traffic-light-with-4-different-"),
                LawPoint("Signal before you turn or stop",
                         "Before turning or stopping, make sure it’s safe and signal with your turn signal or a hand signal.",
                         law: "mcl-257-648", focus: "MCL 257.648(1)"),
                LawPoint("Pull over for sirens",
                         "When an emergency vehicle is coming with lights and a siren, pull to the right edge of the road, clear of intersections, and stop until it passes.",
                         law: "mcl-257-653", focus: "MCL 257.653(1)"),
                LawPoint("Move over for stopped emergency vehicles",
                         "When you pass a stopped emergency vehicle with flashing lights, slow to at least 10 mph under the limit and move over a lane if you can.",
                         law: "mcl-257-653a", focus: "MCL 257.653a(1)")
            ]),

        LawTopic(
            id: "phones", title: "Phones & Distraction", systemImage: "iphone.slash",
            blurb: "Michigan’s hands-free law, and what you can still do.",
            question: "What are the rules for using a phone while driving in Michigan?",
            points: [
                LawPoint("Hands off your phone",
                         "You can’t hold or use a phone while driving, and that includes stopping at a red light or in traffic. “Holding” means supporting it with any part of your hands, arms, or shoulders.",
                         law: "mcl-257-602b", focus: "MCL 257.602b(1)"),
                LawPoint("What’s still allowed",
                         "Hands-free and voice calls, a single tap or swipe to start or end something, navigation you don’t type into by hand, your car’s built-in screen, a mounted phone used the same ways, and a dash cam that’s just recording.",
                         law: "mcl-257-602b", focus: "MCL 257.602b(3)"),
                LawPoint("Emergencies are an exception",
                         "You can call or text 911 to report a crash, a fire, a road hazard, a dangerous driver, or a crime.",
                         law: "mcl-257-602b", focus: "MCL 257.602b(3)"),
                LawPoint("Fines",
                         "A first ticket is $100 or 16 hours of community service. After that it’s $250 or 24 hours. Fines double if you cause a crash, and 3 tickets in 3 years means a driver improvement course.",
                         law: "mcl-257-602b", focus: "MCL 257.602b(4)"),
                LawPoint("Teen drivers can’t use phones at all",
                         "Drivers with a level 1 or level 2 graduated license can’t talk on a phone while driving, even hands-free or through the car’s system, except in an emergency.",
                         law: "msp-faq-is-it-against-the-law-to-talk-on-a-cell-phone-while-driving-")
            ]),

        LawTopic(
            id: "impaired-driving", title: "DUI / OWI", systemImage: "wineglass",
            blurb: "Legal limits, breath tests, marijuana, and open containers.",
            question: "What are the impaired driving laws in Michigan, including breath test refusals?",
            points: [
                LawPoint("The legal limit is 0.08",
                         "You can’t drive with a blood alcohol content of 0.08 or more, or while under the influence of alcohol or drugs at any level. Michigan calls this operating while intoxicated (OWI).",
                         law: "mcl-257-625", focus: "MCL 257.625(1)"),
                LawPoint("0.17 or higher brings tougher penalties",
                         "Michigan treats a blood alcohol content of 0.17 or more as its own, more serious offense.",
                         law: "mcl-257-625", focus: "MCL 257.625(1)"),
                LawPoint("Under 21: zero tolerance",
                         "Drivers under 21 can’t have any alcohol in their system, starting at 0.02.",
                         law: "mcl-257-625", focus: "MCL 257.625(6)"),
                LawPoint("Roadside breath test",
                         "If an officer has reason to believe you’ve been drinking, they can ask for a preliminary breath test. Refusing it is a civil infraction.",
                         law: "mcl-257-625a", focus: "MCL 257.625a(2)"),
                LawPoint("Chemical test after an arrest",
                         "By driving in Michigan, you’ve agreed to a breath, blood, or urine test if you’re arrested for OWI. If you refuse, the officer can’t test you without a court order, but you’ll lose your license and get 6 points on your record.",
                         law: "mcl-257-625a", focus: "MCL 257.625a(6)"),
                LawPoint("Marijuana and driving",
                         "Marijuana is legal for adults 21 and older, but not while driving. You can’t drive under its influence, use it while driving, or smoke it in a vehicle on a public road.",
                         law: "mcl-333-27954"),
                LawPoint("No open containers",
                         "Open alcohol can’t be in the passenger area of a vehicle on the road, and that includes the glove box. It’s a misdemeanor.",
                         law: "mcl-257-624a", focus: "MCL 257.624a(1)")
            ]),

        LawTopic(
            id: "seat-belts", title: "Seat Belts & Car Seats", systemImage: "figure.seated.seatbelt",
            blurb: "Who has to buckle up, and car seat rules for kids.",
            question: "What are the seat belt and child car seat laws in Michigan?",
            points: [
                LawPoint("Driver and front seat buckle up",
                         "The driver and every front-seat passenger have to wear a seat belt, and so does anyone 13 to 15 anywhere in the car. The ticket is $25 and adds no points.",
                         law: "mcl-257-710e", focus: "MCL 257.710e(3)"),
                LawPoint("Rear-facing until 2",
                         "Kids ride in a rear-facing car seat until they’re 2 or outgrow the seat’s limits.",
                         law: "mcl-257-710d", focus: "MCL 257.710d(2)"),
                LawPoint("Forward-facing harness until 5",
                         "Next comes a forward-facing seat with a harness, until they’re 5 or outgrow it.",
                         law: "mcl-257-710d", focus: "MCL 257.710d(2)"),
                LawPoint("Booster seat until 8 or 4′9″",
                         "Then a booster seat with a lap and shoulder belt, until they’re 8 or 4 feet 9 inches tall.",
                         law: "mcl-257-710d", focus: "MCL 257.710d(2)"),
                LawPoint("Kids under 13 ride in back",
                         "Children under 13 have to ride in the back seat if the car has one, unless the back seats are already full of kids. A rear-facing seat can go up front only if the passenger air bag is off.",
                         law: "mcl-257-710d", focus: "MCL 257.710d(4)")
            ]),

        LawTopic(
            id: "licensing-insurance", title: "Licensing & Insurance", systemImage: "person.text.rectangle",
            blurb: "Your license, registration, and Michigan’s no-fault insurance.",
            question: "What insurance and registration documents do I need to carry while driving in Michigan?",
            points: [
                LawPoint("Carry your license",
                         "Keep your driver’s license with you whenever you drive.",
                         law: "mcl-257-311"),
                LawPoint("Don’t drive on a suspended license",
                         "Driving while suspended, revoked, or never licensed is a misdemeanor. A first offense can bring up to 93 days in jail or a $500 fine, and your suspension gets longer.",
                         law: "mcl-257-904", focus: "MCL 257.904(3)"),
                LawPoint("Michigan requires no-fault insurance",
                         "If you own a car registered in Michigan, you have to carry no-fault coverage: personal injury protection, property protection, and liability.",
                         law: "mcl-500-3101", focus: "MCL 500.3101(1)"),
                LawPoint("A photo of your registration counts",
                         "A digital photo of a valid registration on your phone meets the requirement to carry it.",
                         law: "mcl-257-223", focus: "MCL 257.223(3)"),
                LawPoint("Forgot your proof of insurance?",
                         "If you had insurance but couldn’t show it, bring proof to the court before your appearance date and there’s no fine. Knowingly showing fake proof is a misdemeanor.",
                         law: "mcl-257-328", focus: "MCL 257.328(3)")
            ]),

        LawTopic(
            id: "accidents", title: "Accidents", systemImage: "car.side.rear.and.collision.and.car.side.front",
            blurb: "What you’re required to do after a crash.",
            question: "What am I legally required to do after a car accident in Michigan?",
            points: [
                LawPoint("Stop and stay",
                         "If you’re in a crash, stop right away and stay until you’ve shared your information, or report it to police. Leaving the scene of a crash where someone is seriously hurt or killed is a felony.",
                         law: "mcl-257-617", focus: "MCL 257.617(1)"),
                LawPoint("Share your information and help",
                         "Give your name, address, and plate number, and show your license to the other driver, the person hit, or police. Help anyone injured get medical care.",
                         law: "mcl-257-619"),
                LawPoint("Hit a parked car?",
                         "Stop and find the owner, or report it to the nearest police officer if you can’t.",
                         law: "mcl-257-620"),
                LawPoint("Report it to police",
                         "If anyone is hurt or killed, or there’s about $1,000 or more in damage, report the crash to police right away.",
                         law: "mcl-257-622")
            ]),

        LawTopic(
            id: "tickets-fines", title: "Tickets & Fines", systemImage: "hammer",
            blurb: "Civil infractions, points, and how to fight a ticket.",
            question: "How do traffic tickets, fines, and points work in Michigan?",
            points: [
                LawPoint("Most tickets are civil infractions",
                         "Most traffic tickets aren’t crimes. The fine is usually up to $100 plus court costs and a $40 assessment, and the court can let you pay over time.",
                         law: "mcl-257-907", focus: "MCL 257.907(2)"),
                LawPoint("Points on your record",
                         "Tickets add points. For example, careless driving or running a red light adds 3, and most other moving violations add 2. At 9 points, the Secretary of State can call you in for an interview.",
                         law: "mcl-257-320a"),
                LawPoint("Fix-it tickets",
                         "If you got a ticket for broken equipment and fix it before your court date, with an officer’s sign-off, the court waives the fine.",
                         law: "mcl-257-907", focus: "MCL 257.907(9)"),
                LawPoint("Careless driving",
                         "Driving carelessly in a way likely to put people or property at risk is a civil infraction. Reckless driving, with willful disregard for safety, is a misdemeanor.",
                         law: "mcl-257-626b"),
                LawPoint("No ticket quotas",
                         "Michigan police can’t be required to write a set number of tickets.",
                         law: "msp-faq-i-have-always-thought-police-have-monthly-ticket-quotas-to-m"),
                LawPoint("Fight it in court",
                         "If you disagree with a ticket, the place to dispute it is in court, not at the roadside.",
                         law: "msp-traffic-stop")
            ]),

        LawTopic(
            id: "guns", title: "Guns in the Car", systemImage: "lock.shield",
            blurb: "What concealed pistol license holders must tell an officer.",
            question: "What do I need to tell an officer during a traffic stop in Michigan if I have a gun in the car?",
            points: [
                LawPoint("Tell the officer right away",
                         "If you have a concealed pistol license and you’re carrying, tell the officer immediately when you’re stopped. A first miss is a $500 fine and a 6-month license suspension.",
                         law: "mcl-28-425f", focus: "MCL 28.425f(3)"),
                LawPoint("Carry your license and ID",
                         "When you carry, keep your pistol license and your driver’s license or state ID with you, and show both when an officer asks.",
                         law: "mcl-28-425f", focus: "MCL 28.425f(1)"),
                LawPoint("No license, no pistol in the car",
                         "Without a license, having a pistol in a vehicle you’re driving or riding in, concealed or not, is a felony with up to 5 years in prison.",
                         law: "mcl-750-227", focus: "MCL 750.227(2)")
            ])
    ]
}

// MARK: - Law summaries

/// A plain-language summary of each law the Laws tab links to, shown with a link to the official
/// source instead of the full text. Written from the text in LawLibrary.json, so check these when the
/// library is refreshed. Sal's answers in Chat still use the full bundled text.
extension LawLibrary.Document {
    var plainSummary: String? { Self.plainSummaries[id] }

    private static let plainSummaries: [String: String] = [
        // U.S. Constitution
        "us-const-amend-1":
            "The First Amendment protects freedom of speech, freedom of the press, freedom of religion, the right to gather peacefully, and the right to ask the government to fix a wrong. Courts have held that it covers openly recording police doing their jobs in public.",
        "us-const-amend-4":
            "The Fourth Amendment protects you, your home, your papers, and your belongings from unreasonable searches and seizures. A warrant can only be issued with probable cause, backed by a sworn statement, and it has to describe the place to be searched and what will be seized.",
        "us-const-amend-5":
            "The Fifth Amendment says nobody can be forced to be a witness against themselves in a criminal case. That’s why you can stay silent when police ask questions. It also guarantees due process before the government takes your life, liberty, or property.",

        // Michigan Constitution
        "mcl-Article-I-11":
            "Michigan’s Constitution protects your person, home, papers, belongings, electronic data, and electronic communications from unreasonable searches and seizures. Any warrant, including one to look at your phone’s data, has to describe what it covers and be based on probable cause, sworn under oath.",

        // Michigan Vehicle Code
        "mcl-257-223":
            "You have to keep your registration in the car or on you, and show it when a police officer asks. A paper copy, an electronic copy, or a photo of it on your phone all count. If you show it on your phone, the officer can only look at the registration, not anything else on the phone. Not having it is a civil infraction.",
        "mcl-257-311":
            "If you’re licensed, you have to have your driver’s license, or the temporary paper receipt from the Secretary of State, with you whenever you drive. You have to show it when a police officer asks, and the officer has to identify themselves as police.",
        "mcl-257-320a":
            "This is Michigan’s point system. Each ticket or conviction adds points to your driving record: 1 point for going 1 to 5 mph over, up to 6 points for the most serious offenses like drunk driving, reckless driving, or fleeing police. Some tickets, like not having your license on you or a car seat violation, add no points. At 9 points, the Secretary of State can call you in for a meeting about your driving.",
        "mcl-257-328":
            "When a police officer asks, you have to show proof that your car is insured, and an electronic copy on your phone counts. If you had insurance but couldn’t show it, bring proof to the court before your appearance date and you won’t be fined. This ticket never adds points, but showing fake proof is a misdemeanor.",
        "mcl-257-602b":
            "Michigan’s hands-free law: you can’t hold or use a phone or other mobile device while driving. That includes calls, texts, video, and social media. Hands-free and voice-only use, a mounted phone, and calling 911 in an emergency are allowed. A first ticket is $100 or 16 hours of community service, and a second is $250 or 24 hours. An officer can’t search you or your car just because of a phone ticket.",
        "mcl-257-617":
            "If you know or think you’ve been in a crash, you have to stop right away and stay until you’ve shared your information and helped anyone who’s hurt. If you leave and someone is seriously injured or killed, it’s a felony with up to 5 years in prison, or up to 15 years if you caused a crash that killed someone.",
        "mcl-257-619":
            "After a crash with another person or an occupied car, you have to give your name, address, and registration number, and the owner’s name and address, to the police or the other people involved. You also have to show your driver’s license and help anyone who’s hurt get medical care.",
        "mcl-257-620":
            "If you hit a parked or unattended car, you have to stop right away and either find the owner and give them your name and address, or report it to the nearest police officer.",
        "mcl-257-622":
            "If a crash hurts or kills anyone, or causes what looks like $1,000 or more in property damage, the driver has to report it to the nearest police station or officer right away.",
        "mcl-257-624a":
            "Drivers and passengers can’t have an open or unsealed container of alcohol in the passenger area of a car on a road or in a public parking lot. Put open containers in the trunk. If the car has no trunk, a locked glove box or behind the last upright seat is okay. A violation is a misdemeanor.",
        "mcl-257-625":
            "This is Michigan’s drunk and drugged driving law, called operating while intoxicated (OWI). You can’t drive while under the influence of alcohol or drugs, or with a blood alcohol content of 0.08 or more. A level of 0.17 or more is a more serious offense. Drivers under 21 can’t have any alcohol in their system. Penalties are much stronger if a child under 16 is in the car, or if someone is hurt or killed.",
        "mcl-257-625a":
            "If an officer has reason to believe alcohol or drugs affected your driving, they can ask you to take a roadside breath test. Refusing it is a civil infraction. After an arrest for OWI, refusing the official breath, blood, or urine test means no test without a court order, but your license is suspended and you get 6 points. You can also ask for a second test by someone you choose.",
        "mcl-257-626b":
            "Driving carelessly or negligently in a way likely to endanger people or property is a civil infraction. It applies on roads, frozen lakes, and parking lots. Careless driving adds 3 points to your record.",
        "mcl-257-627":
            "Michigan’s speed law. Always drive at a speed that’s safe for traffic, the road, and the weather, and that lets you stop within the distance you can see ahead. Unless a different limit is posted, freeways are 70 mph with a 55 mph minimum, other highways are 55 mph, and business districts, parks, and neighborhoods are generally 25 mph. Work zones with a closed lane are 45 mph unless posted otherwise.",
        "mcl-257-648":
            "Before you turn or stop, make sure it’s safe, then signal with your turn signal or a hand signal. For hand signals, stick your left arm straight out for a left turn, up for a right turn, and down to stop or slow down. Not signaling is a civil infraction.",
        "mcl-257-653":
            "When an emergency vehicle with flashing red or blue lights and a siren is coming, pull over to the right side of the road, clear of any intersection, and stop until it passes, unless an officer tells you otherwise. Not yielding is a civil infraction.",
        "mcl-257-653a":
            "Michigan’s move over law. When you pass a stopped emergency vehicle with flashing lights, slow down to at least 10 mph below the speed limit and move over a lane if you safely can. If you can’t move over, slow down and pass with caution. Breaking this law is a misdemeanor, and it’s a felony if a responder is hurt or killed.",
        "mcl-257-710d":
            "Kids have to ride in the right car seat for their age and size. Rear-facing until at least 2, then a forward-facing seat with a harness until at least 5, then a booster seat until they’re 8 or 4 feet 9 inches tall, then a seat belt. Children under 13 ride in the back seat when there’s room. A violation is a civil infraction with no points.",
        "mcl-257-710e":
            "The driver and every front-seat passenger have to wear a seat belt. Passengers 13 to 15 have to buckle up in any seat. A few vehicles are exempt, like cars built before 1965, buses, and motorcycles, and so are people with a doctor’s note. Not wearing a belt is a $25 civil infraction with no points.",
        "mcl-257-904":
            "You can’t drive if your license is suspended, revoked, or denied, or if you’ve never had one, and you can’t knowingly let someone in that situation drive your car. A first offense is a misdemeanor with up to 93 days in jail or a $500 fine, and the suspension gets longer. Penalties are much higher if someone is hurt or killed.",
        "mcl-257-907":
            "Most traffic tickets are civil infractions, not crimes. The fine is usually up to $100 plus court costs and other assessments, and the court can let you pay over time. If you got a ticket for broken equipment and get it fixed before your court date, the court can waive the fine.",

        // Michigan Penal Code and other acts
        "mcl-750-81d":
            "It’s a felony to assault, resist, obstruct, or endanger a police officer, firefighter, or medical responder you know is doing their job. Obstructing includes knowingly refusing a lawful command. The penalty is up to 2 years in prison, and much more if the responder is hurt or killed.",
        "mcl-750-227":
            "You can’t carry a pistol concealed on you, or anywhere in a car you’re driving or riding in, without a license to carry it, except on your own property or at your home or business. Carrying concealed knives like daggers or other dangerous weapons is also illegal, apart from a hunting knife carried for hunting. A violation is a felony with up to 5 years in prison.",
        "mcl-750-479a":
            "When an officer signals you to stop with their hand, voice, lights, or siren, you have to stop. Speeding up, turning off your lights, or otherwise trying to get away is fleeing and eluding. Even the lowest degree is a felony with up to 2 years in prison, and it gets much more serious if anyone is hurt or killed.",
        "mcl-750-539a":
            "Definitions for Michigan’s eavesdropping law. A private place is somewhere you can reasonably expect to be safe from intrusion or surveillance, and it doesn’t include places the public can get to. Eavesdropping means listening to or recording other people’s private conversation without permission from everyone in it.",
        "mcl-750-539c":
            "It’s a felony to use a device to secretly listen in on or record a private conversation without the consent of everyone in it. The penalty is up to 2 years in prison or a $2,000 fine.",
        "mcl-780-651":
            "A search warrant is issued by a judge or magistrate after an officer swears to the facts in an affidavit, and only if the judge finds probable cause. The affidavit and the warrant can be handled electronically, but the officer needs proof the judge signed before carrying it out.",
        "mcl-28-425f":
            "If you have a concealed pistol license and you’re carrying, keep your pistol license and your driver’s license or state ID with you, and show both when an officer asks. When you’re stopped, you have to tell the officer right away that you’re carrying. Not telling them is a $500 fine and a 6-month license suspension the first time.",
        "mcl-333-27954":
            "Michigan’s recreational marijuana law doesn’t allow driving or being in control of a vehicle while under the influence of marijuana, or smoking it in a vehicle on a public road. It also doesn’t allow using it in public or giving it to anyone under 21.",
        "mcl-500-3101":
            "If you own a car that has to be registered in Michigan, you have to carry no-fault auto insurance: personal injury protection, property protection, and liability coverage. It has to be in effect whenever the car is driven on a road.",

        // Michigan State Police
        "msp-traffic-stop":
            "Michigan State Police advice for traffic stops. Pull to the right as soon as it’s safe, stay in your car, roll your window down, and keep your hands on the steering wheel. Hand over your license, registration, and insurance when asked, and it’s okay to ask why you were stopped if the officer doesn’t say. If you get a ticket, don’t argue at the roadside. Court is the place to dispute it.",
        "msp-faq-can-i-turn-left-on-a-red-light":
            "Yes, in one case. After coming to a full stop, you can turn left on red from a one-way or two-way street onto a one-way street going left, unless a sign, signal, or marking says you can’t.",
        "msp-faq-how-do-i-treat-a-dark-traffic-signal-at-an-intersection":
            "If a traffic light has lost power and there’s no officer, stop sign, or temporary signal there, treat the intersection as a four-way stop. Stop, yield to vehicles already in or close to the intersection, and go through carefully.",
        "msp-faq-i-have-always-thought-police-have-monthly-ticket-quotas-to-m":
            "Michigan State Police say ticket quotas are illegal in Michigan. Under MCL 257.750, a police officer can’t be required to write a set number of tickets.",
        "msp-faq-i-recently-encountered-a-new-traffic-light-with-4-different-":
            "On the newer four-light left-turn signals, a flashing yellow arrow means you can turn left once oncoming traffic is clear. A steady green arrow means you can turn, a steady yellow arrow means the arrow is about to turn red so get ready to stop, and a steady red arrow means stop.",
        "msp-faq-is-it-against-the-law-to-talk-on-a-cell-phone-while-driving-":
            "Yes, unless it’s hands-free. Michigan’s law bans holding or using a phone while driving, including calls, texts, and social media. Drivers with a Level 1 or Level 2 graduated license can’t use a cell phone at all while driving, including the car’s voice system, except for emergency calls.",
        "msp-faq-my-husband-just-got-a-ticket-for-running-a-yellow-light-how-":
            "A yellow light means stop if you can do it safely. Under MCL 257.612, you’re only allowed to go through a yellow when stopping safely isn’t possible, so not speeding up isn’t enough.",
    ]
}

// MARK: - Favorites

/// Topics and laws someone starred, kept on this device only.
@MainActor
@Observable
final class FavoriteLaws {
    static let shared = FavoriteLaws()

    private(set) var topicIDs: [String]
    private(set) var lawIDs: [String]

    private let defaults: UserDefaults
    private static let topicsKey = "favoriteTopicIDs"
    private static let lawsKey = "favoriteLawIDs"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        topicIDs = defaults.stringArray(forKey: Self.topicsKey) ?? []
        lawIDs = defaults.stringArray(forKey: Self.lawsKey) ?? []
    }

    var isEmpty: Bool { topicIDs.isEmpty && lawIDs.isEmpty }
    var count: Int { topicIDs.count + lawIDs.count }

    var topics: [LawTopic] { topicIDs.compactMap(LawTopic.topic(id:)) }
    var laws: [LawLibrary.Document] {
        let documents = LawLibrary.shared.documents
        return lawIDs.compactMap { id in documents.first { $0.id == id } }
    }

    func contains(topic id: String) -> Bool { topicIDs.contains(id) }
    func contains(law id: String) -> Bool { lawIDs.contains(id) }

    func toggle(topic id: String) {
        if let index = topicIDs.firstIndex(of: id) { topicIDs.remove(at: index) } else { topicIDs.append(id) }
        defaults.set(topicIDs, forKey: Self.topicsKey)
    }

    func toggle(law id: String) {
        if let index = lawIDs.firstIndex(of: id) { lawIDs.remove(at: index) } else { lawIDs.append(id) }
        defaults.set(lawIDs, forKey: Self.lawsKey)
    }
}
