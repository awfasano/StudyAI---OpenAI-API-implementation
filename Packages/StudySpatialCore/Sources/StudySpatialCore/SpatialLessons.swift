import Foundation

/// A focused spatial exercise tied to an existing, independently authored study pack.
public enum SpatialLesson: String, CaseIterable, Identifiable, Sendable {
    case biology
    case calculus
    case history

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .biology: "Chromosome shuffle"
        case .calculus: "Rate → amount"
        case .history: "Rights in motion"
        }
    }

    public var subtitle: String {
        switch self {
        case .biology: "One replication. Two divisions."
        case .calculus: "Connect rate, signed area, and amount."
        case .history: "Compare action, legal change, and lasting barriers."
        }
    }

    public var sourcePackID: String {
        switch self {
        case .biology: "ap-biology-meiosis-genetic-variation"
        case .calculus: "ap-calculus-ab-accumulation-definite-integrals"
        case .history: "ap-us-history-civil-rights-social-change"
        }
    }

    public var courseTitle: String {
        switch self {
        case .biology: "AP Biology"
        case .calculus: "AP Calculus AB"
        case .history: "AP U.S. History"
        }
    }

    public var overview: String {
        switch self {
        case .biology:
            "Follow two homologous chromosome pairs through replication and two divisions. Homologs separate in meiosis I; sister chromatids separate in meiosis II. Count what EACH cell contains."
        case .calculus:
            "A tank starts with 20 liters. Its net rate is R(t) = 4 − 2t liters per minute, from 0 to 3 minutes. Move through time to connect the rate, the signed area, and the amount in the tank."
        case .history:
            "Explore selected U.S. civil-rights milestones from 1954 to 1968. Compare organizing and legal reforms with the resistance and inequality that remained. A sequence of dates does not, by itself, establish cause and effect."
        }
    }

    public var modelNote: String {
        switch self {
        case .biology:
            "Simplified invented organism: 2n = 4. Crossing over is omitted. Colors and labels track parental origin; chromosome lengths and cell shapes are schematic. C measures the DNA in one unreplicated haploid set. The four products are not a model of four functional human eggs."
        case .calculus:
            "Original practice model, valid for 0 ≤ t ≤ 3 minutes. A(t) = 20 + 4t − t² liters. Signed area gives net change; add the initial amount to find the final amount. A net rate does not specify separate inflow and outflow. Display depth is decorative."
        case .history:
            "Six selected milestones, not the whole movement. Dates establish order; they do not mean that every earlier event directly caused every later event. Legal change and lived outcomes are distinct. The practice scenario is invented."
        }
    }

    public var checks: [ConceptCheck] {
        switch self {
        case .biology:
            [
                ConceptCheck(
                    id: "meiosis-haploid-after-one",
                    prompt: "After meiosis I, why is EACH cell haploid even though its chromosomes are duplicated?",
                    options: [
                        "All its DNA has been copied a second time.",
                        "It has one member of each homolog pair.",
                        "It has no sister chromatids remaining.",
                        "Half of every DNA molecule has been destroyed."
                    ],
                    correctOptionIndex: 1,
                    explanation: "Haploid counts chromosome sets, not whether the DNA has been copied. Each cell has one homolog from each pair, with two sister chromatids still joined in each chromosome."
                ),
                ConceptCheck(
                    id: "meiosis-replication-count",
                    prompt: "In this 2n = 4 model, what does the cell contain just after DNA replication, before chromosome separation?",
                    options: [
                        "8 chromosomes and 8 chromatids.",
                        "2 chromosomes and 4 chromatids.",
                        "4 chromosomes and 4 chromatids.",
                        "4 chromosomes and 8 chromatids."
                    ],
                    correctOptionIndex: 3,
                    explanation: "Replication doubles DNA but does not double the chromosome count at this stage. Each of the four chromosomes has two joined sister chromatids. There is no normal DNA replication between meiosis I and II."
                )
            ]
        case .calculus:
            [
                ConceptCheck(
                    id: "accumulation-initial-amount",
                    prompt: "At 3 minutes, why are there 23 liters in the tank rather than 3 liters?",
                    options: [
                        "Add the 3-liter net change to the initial 20 liters.",
                        "The net rate at 3 minutes is 23 liters per minute.",
                        "All areas below the rate graph must be positive.",
                        "The tank gained 23 liters after the timer began."
                    ],
                    correctOptionIndex: 0,
                    explanation: "The integral of R from 0 to 3 is 3 liters: 4 liters gained before minute 2, then a 1-liter net loss. The final amount is 20 + 3 = 23 liters."
                ),
                ConceptCheck(
                    id: "accumulation-positive-but-decreasing",
                    prompt: "Between 2 and 3 minutes, why does the amount decrease while remaining above its initial 20 liters?",
                    options: [
                        "A positive amount must have a positive derivative.",
                        "The signed area before minute 2 disappears.",
                        "The rate is negative, but the accumulated net change is still positive.",
                        "The rate and amount always have the same numerical value."
                    ],
                    correctOptionIndex: 2,
                    explanation: "A′(t) = R(t) is negative after minute 2, so the amount decreases. Earlier positive change still exceeds the later loss. The maximum amount is 24 liters at t = 2."
                )
            ]
        case .history:
            [
                ConceptCheck(
                    id: "rights-gains-and-barriers",
                    prompt: "Invented practice: a 1966 organizer reports new voter registrations and continued intimidation. What does this most directly support?",
                    options: [
                        "The new law immediately removed every voting barrier.",
                        "Legal gains and continuing barriers could coexist.",
                        "No voting-rights legislation had been enacted.",
                        "Every locality had exactly the same experience."
                    ],
                    correctOptionIndex: 1,
                    explanation: "The report supports both a gain and a continuing barrier in that locality. It does not establish nationwide uniformity or show that a law either solved everything or changed nothing."
                ),
                ConceptCheck(
                    id: "rights-ruling-versus-implementation",
                    prompt: "What is the strongest distinction between the Brown decision and actual school desegregation?",
                    options: [
                        "Brown addressed only discrimination in voting.",
                        "Brown guaranteed immediate integration of every school.",
                        "Implementation never required further action.",
                        "The ruling changed constitutional doctrine, while implementation faced resistance."
                    ],
                    correctOptionIndex: 3,
                    explanation: "Brown rejected state-imposed segregation in public schools in 1954. The ruling and its implementation were different stages; resistance and enforcement shaped what happened afterward."
                )
            ]
        }
    }
}

public struct ConceptCheck: Identifiable, Sendable {
    public let id: String
    public let prompt: String
    public let options: [String]
    public let correctOptionIndex: Int
    public let explanation: String

    public init(id: String, prompt: String, options: [String], correctOptionIndex: Int, explanation: String) {
        self.id = id
        self.prompt = prompt
        self.options = options
        self.correctOptionIndex = correctOptionIndex
        self.explanation = explanation
    }
}

/// Counts refer to each complete cell at a checkpoint, not a transient anaphase cell.
/// The model contains two homolog pairs (2n = 4) and omits crossing over.
public enum MeiosisStage: String, CaseIterable, Identifiable, Sendable {
    case beforeReplication
    case afterReplication
    case divisionOne
    case divisionTwo

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .beforeReplication: "Before replication"
        case .afterReplication: "After replication"
        case .divisionOne: "After meiosis I"
        case .divisionTwo: "After meiosis II"
        }
    }

    public var explanation: String {
        switch self {
        case .beforeReplication:
            "One diploid cell has two homolog pairs: four unduplicated chromosomes. Each chromosome is represented by one chromatid. The cell has two chromosome sets and 2C DNA."
        case .afterReplication:
            "DNA has been copied once. Each of four chromosomes now has two joined sister chromatids, giving eight chromatids. The cell remains diploid: DNA doubled to 4C, but chromosome sets did not double."
        case .divisionOne:
            "Homologs have separated into two cells. EACH cell has two duplicated chromosomes and four chromatids. It is haploid with 2C DNA. Sister chromatids remain joined, and no DNA replication occurs before the next division."
        case .divisionTwo:
            "Sister chromatids have separated. EACH of four products has two unduplicated chromosomes and 1C DNA. Each product contains one member of each homolog pair."
        }
    }

    public var cellCount: Int {
        switch self {
        case .beforeReplication, .afterReplication: 1
        case .divisionOne: 2
        case .divisionTwo: 4
        }
    }

    public var chromosomesPerCell: Int {
        switch self {
        case .beforeReplication, .afterReplication: 4
        case .divisionOne, .divisionTwo: 2
        }
    }

    public var chromatidsPerCell: Int {
        switch self {
        case .beforeReplication, .divisionOne: 4
        case .afterReplication: 8
        case .divisionTwo: 2
        }
    }

    public var dnaContent: String {
        switch self {
        case .beforeReplication, .divisionOne: "2C"
        case .afterReplication: "4C"
        case .divisionTwo: "1C"
        }
    }

    public var ploidy: String {
        switch self {
        case .beforeReplication, .afterReplication: "2n · diploid"
        case .divisionOne, .divisionTwo: "n · haploid"
        }
    }
}

/// The tank model is valid on 0...3 minutes. Calculations clamp input to that domain
/// to keep display geometry finite; the model is not extrapolated beyond it.
public enum CalculusLesson {
    /// Clamps finite input to 0...3; NaN maps to 0 and infinities to their nearest endpoint.
    public static func boundedTime(_ time: Double) -> Double {
        if time.isNaN { return 0 }
        return min(3, max(0, time))
    }

    /// Net rate in liters per minute.
    public static func rate(at time: Double) -> Double {
        4 - 2 * boundedTime(time)
    }

    /// Amount in liters, including the initial 20 liters.
    public static func amount(at time: Double) -> Double {
        20 + netChange(at: time)
    }

    /// Signed integral of the rate from zero to the bounded time, in liters.
    public static func netChange(at time: Double) -> Double {
        let time = boundedTime(time)
        return 4 * time - time * time
    }

    /// Nonnegative contribution above the rate graph's time axis, in liters.
    public static func positiveArea(to time: Double) -> Double {
        let time = min(2, boundedTime(time))
        return 4 * time - time * time
    }

    /// Signed (nonpositive) contribution below the time axis, in liters.
    /// At 3 minutes this is −1, so positiveArea + negativeArea equals netChange.
    public static func negativeArea(to time: Double) -> Double {
        netChange(at: time) - positiveArea(to: time)
    }
}

public struct HistoryEvent: Identifiable, Sendable {
    public let id: String
    public let year: Int
    public let endYear: Int?
    public let title: String
    public let action: String
    public let change: String
    public let limitation: String

    public init(id: String, year: Int, endYear: Int? = nil, title: String, action: String, change: String, limitation: String) {
        self.id = id
        self.year = year
        self.endYear = endYear
        self.title = title
        self.action = action
        self.change = change
        self.limitation = limitation
    }
}

public enum HistoryLesson {
    /// A selected chronology, not an exhaustive account or a chain of proven causes.
    public static let events: [HistoryEvent] = [
        HistoryEvent(
            id: "brown-1954", year: 1954, title: "Brown v. Board of Education",
            action: "Litigation challenged state-imposed segregation in public schools.",
            change: "The Supreme Court ruled that racial segregation in public schools was unconstitutional.",
            limitation: "The ruling did not immediately integrate every school. Implementation faced resistance and required further action."
        ),
        HistoryEvent(
            id: "montgomery-1955", year: 1955, endYear: 1956, title: "Montgomery bus boycott",
            action: "Community members sustained a boycott through carpools, organizing, fundraising, and collective participation.",
            change: "The boycott applied economic pressure against segregated buses, alongside a successful federal legal challenge.",
            limitation: "The campaign depended on broad community effort and legal action, not one isolated act or one leader alone."
        ),
        HistoryEvent(
            id: "freedom-rides-1961", year: 1961, title: "Freedom Rides",
            action: "Interracial groups used direct action to challenge segregation in interstate travel.",
            change: "The rides exposed defiance of existing desegregation rulings and pressured federal officials to enforce protections.",
            limitation: "Legal protections still required enforcement; riders faced violence, arrest, and local resistance."
        ),
        HistoryEvent(
            id: "civil-rights-act-1964", year: 1964, title: "Civil Rights Act",
            action: "Activism and political organizing pressed Congress to adopt federal civil-rights legislation.",
            change: "The 1964 act prohibited discrimination in covered public accommodations and employment, among other provisions.",
            limitation: "Enactment did not automatically remove resistance, economic inequality, or discrimination in daily life."
        ),
        HistoryEvent(
            id: "voting-rights-act-1965", year: 1965, title: "Voting Rights Act",
            action: "Voting-rights campaigns pressed for federal action against discriminatory practices.",
            change: "The 1965 act supplied stronger federal enforcement tools against racial discrimination in voting.",
            limitation: "It did not first create the constitutional protection: the Fifteenth Amendment dated to 1870. Enforcement and local conditions mattered."
        ),
        HistoryEvent(
            id: "fair-housing-act-1968", year: 1968, title: "Fair Housing Act",
            action: "Housing-rights activism and political pressure helped advance federal legislation.",
            change: "The 1968 law prohibited specified forms of discrimination in housing, including racial discrimination.",
            limitation: "A legal ban did not instantly eliminate residential segregation, unequal wealth, or barriers to obtaining housing."
        )
    ]
}
