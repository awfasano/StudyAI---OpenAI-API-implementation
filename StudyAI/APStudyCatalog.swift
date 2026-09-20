import Foundation

struct APStudyUnit: Identifiable, Equatable {
    let number: Int
    let title: String
    var id: Int { number }
}

/// Original practice, mapped to a course unit rather than copied from exam items.
struct APStudyCard: Identifiable, Equatable {
    let id: String
    let unitNumber: Int
    let topic: String
    let skill: String
    let question: String
    let answer: String

    var practiceCard: StudyPracticeCard {
        StudyPracticeCard(id: id, question: question, answer: answer)
    }
}

struct APStudyCourse: Identifiable, Equatable {
    let id: String
    let title: String
    let shortTitle: String
    let subtitle: String
    let symbol: String
    /// Matches the existing generator and saved-history collection names.
    let subject: String
    let field: String
    let units: [APStudyUnit]
    let starterCards: [APStudyCard]
    let frameworkURL: URL
    let generatorContext: String

    var practiceCards: [StudyPracticeCard] { starterCards.map(\.practiceCard) }

    func cards(inUnit number: Int) -> [APStudyCard] {
        starterCards.filter { $0.unitNumber == number }
    }
}

/// Unit mappings checked against the linked College Board course frameworks on
/// September 19, 2026. Prompts and explanations are independently authored.
/// This is a small starting collection, not a full syllabus or an exam simulator.
/// Recheck the linked frameworks when extending or releasing the catalog.
enum APStudyCatalog {
    static let practiceNotice = "Original starter practice by AIcademy. Not official AP questions or a complete course. AIcademy is not affiliated with or endorsed by College Board."

    static let courses: [APStudyCourse] = [biology, calculusAB, usHistory]

    static func course(id: String) -> APStudyCourse? {
        courses.first { $0.id == id }
    }

    static let biology = APStudyCourse(
        id: "ap-biology",
        title: "AP Biology",
        shortTitle: "AP Bio",
        subtitle: "Connect the evidence. Explain the living world.",
        symbol: "leaf.fill",
        subject: "Science",
        field: "Biology",
        units: [
            APStudyUnit(number: 1, title: "Chemistry of Life"),
            APStudyUnit(number: 2, title: "Cells"),
            APStudyUnit(number: 3, title: "Cellular Energetics"),
            APStudyUnit(number: 4, title: "Cell Communication and Cell Cycle"),
            APStudyUnit(number: 5, title: "Heredity"),
            APStudyUnit(number: 6, title: "Gene Expression and Regulation"),
            APStudyUnit(number: 7, title: "Natural Selection"),
            APStudyUnit(number: 8, title: "Ecology")
        ],
        starterCards: [
            APStudyCard(
                id: "ap-biology-protein-shape", unitNumber: 1,
                topic: "Protein structure and function", skill: "Explain a mechanism",
                question: "A mutation replaces an amino acid buried in a protein with one that has a charged side chain. Explain why the protein might work differently even if its length stays the same.",
                answer: "The substitution can change interactions among side chains and with water, changing how the protein folds. If its shape or binding site changes, its function may change. The effect depends on the position and role of that amino acid; the mutation does not have to change protein length."
            ),
            APStudyCard(
                id: "ap-biology-cell-size", unitNumber: 2,
                topic: "Surface area and exchange", skill: "Use a quantitative model",
                question: "Two cube-shaped cells have side lengths of 1 and 2 arbitrary units. Compare their surface-area-to-volume ratios. Which has more membrane area per unit of cytoplasm?",
                answer: "For a cube, surface area is 6s² and volume is s³. The smaller cell has a ratio of 6:1; the larger has 24:8, or 3:1. The smaller cell has more membrane area per unit volume, which can support exchange. This model alone does not determine a real cell’s overall efficiency."
            ),
            APStudyCard(
                id: "ap-biology-enzyme-evidence", unitNumber: 3,
                topic: "Enzyme experiments", skill: "Evaluate experimental evidence",
                question: "An enzyme reaction makes less product after a chemical is added. Before concluding that the chemical inhibits the enzyme, what comparison and controlled conditions would strengthen the claim?",
                answer: "Compare replicated reactions with and without the chemical, including the same solvent in the control. Keep enzyme and substrate amounts, temperature, pH, and time constant. Measure initial reaction rates. A lower rate supports an inhibitory effect under those conditions, but does not by itself identify the inhibition mechanism."
            ),
            APStudyCard(
                id: "ap-biology-feedback", unitNumber: 4,
                topic: "Signaling and feedback", skill: "Predict a system response",
                question: "A signal activates a receptor, and a downstream protein normally reduces receptor activity. If that protein stops working, predict the response to the same signal and explain your reasoning.",
                answer: "The response may last longer or become stronger because a negative-feedback brake is missing. The receptor can continue driving the pathway. Other controls could limit the effect, so the model predicts a change rather than proving that signaling will continue forever."
            ),
            APStudyCard(
                id: "ap-biology-testcross", unitNumber: 5,
                topic: "Inheritance probabilities", skill: "Interpret a genetic model",
                question: "A plant with a dominant phenotype is crossed with an aa plant. Assuming one gene, complete dominance, and equal offspring survival, how would a roughly 1:1 dominant-to-recessive ratio inform the unknown parent’s genotype?",
                answer: "It supports Aa. An Aa parent produces A and a gametes in equal proportions, while the aa parent contributes only a, giving about half Aa and half aa offspring. AA would predict all dominant offspring. Small samples may depart from the expected ratio by chance."
            ),
            APStudyCard(
                id: "ap-biology-gene-control", unitNumber: 6,
                topic: "Regulating gene expression", skill: "Connect evidence to a mechanism",
                question: "Two cells contain the same gene sequence but produce different amounts of its protein. Give one explanation involving transcription and one involving events after transcription.",
                answer: "Different transcription-factor activity or chromatin accessibility can change how much RNA is made. After transcription, differences in RNA stability, translation rate, or protein degradation can change protein abundance. Matching DNA sequences do not imply matching gene expression."
            ),
            APStudyCard(
                id: "ap-biology-selection", unitNumber: 7,
                topic: "Selection in a population", skill: "Explain change across generations",
                question: "A small fraction of bacteria already carry a heritable resistance trait. After repeated antibiotic exposure, that fraction rises. Explain this change without saying that the bacteria developed resistance because they needed it.",
                answer: "The antibiotic favors resistant variants already present: they survive and reproduce more successfully than susceptible bacteria. Their descendants inherit the trait, increasing its frequency across generations. Selection changes the population; it does not intentionally produce the needed variation."
            ),
            APStudyCard(
                id: "ap-biology-food-web", unitNumber: 8,
                topic: "Food-web interactions", skill: "Make and qualify a prediction",
                question: "In a simple food chain, fish eat grazing insects and those insects eat algae. Predict one possible effect on algae if fish decline, and name evidence you would collect to test it.",
                answer: "More grazing insects may survive, increasing grazing and reducing algae. Track fish, insects, and algal abundance over time and compare similar habitats with different fish levels. Nutrients, light, and other consumers could alter the result, so the prediction needs evidence."
            )
        ],
        frameworkURL: URL(string: "https://apcentral.collegeboard.org/courses/ap-biology")!,
        generatorContext: "Create original study material for AP Biology at an introductory college level. Practice explaining mechanisms, interpreting data, evaluating experiments, and supporting claims with evidence. Include reasoning and identify assumptions. Do not present this as an official exam item or official scoring rubric."
    )

    static let calculusAB = APStudyCourse(
        id: "ap-calculus-ab",
        title: "AP Calculus AB",
        shortTitle: "AP Calc AB",
        subtitle: "See the change. Show why your answer works.",
        symbol: "function",
        subject: "Math",
        field: "Calculus",
        units: [
            APStudyUnit(number: 1, title: "Limits and Continuity"),
            APStudyUnit(number: 2, title: "Differentiation: Definition and Fundamental Properties"),
            APStudyUnit(number: 3, title: "Differentiation: Composite, Implicit, and Inverse Functions"),
            APStudyUnit(number: 4, title: "Contextual Applications of Differentiation"),
            APStudyUnit(number: 5, title: "Analytical Applications of Differentiation"),
            APStudyUnit(number: 6, title: "Integration and Accumulation of Change"),
            APStudyUnit(number: 7, title: "Differential Equations"),
            APStudyUnit(number: 8, title: "Applications of Integration")
        ],
        starterCards: [
            APStudyCard(
                id: "ap-calculus-ab-continuity", unitNumber: 1,
                topic: "A removable discontinuity", skill: "Justify with a limit",
                question: "For x ≠ 3, f(x) = (x² − 9)/(x − 3). What value of f(3) makes f continuous at 3? Explain why substituting 3 into the original fraction is not enough.",
                answer: "Set f(3) = 6. For x ≠ 3, the fraction simplifies to x + 3, so the limit as x approaches 3 is 6. Continuity requires f(3) to equal that limit. Direct substitution gives 0/0, an indeterminate form, rather than the value of the limit."
            ),
            APStudyCard(
                id: "ap-calculus-ab-derivative", unitNumber: 2,
                topic: "Derivative as local change", skill: "Connect representations",
                question: "Let f(x) = x². Find the slope of the tangent at x = 2 using the difference quotient, and explain what that slope says about the graph near x = 2.",
                answer: "The quotient [f(2 + h) − f(2)]/h simplifies to 4 + h for h ≠ 0. Its limit is 4, so f′(2) = 4. Near x = 2, a small change Δx produces an approximate change 4Δx in f. This describes local change, not a constant slope for the whole curve."
            ),
            APStudyCard(
                id: "ap-calculus-ab-chain-rule", unitNumber: 3,
                topic: "The chain rule", skill: "Explain a derivative procedure",
                question: "Differentiate y = (3x² + 1)⁴. Explain the extra factor that would be missing if you treated the inside expression as just x.",
                answer: "y′ = 4(3x² + 1)³ · 6x = 24x(3x² + 1)³. The factor 6x is the derivative of the inside expression. The outer power changes with its input, while that input also changes with x; the chain rule combines both rates."
            ),
            APStudyCard(
                id: "ap-calculus-ab-related-rates", unitNumber: 4,
                topic: "Rates with units", skill: "Model a changing quantity",
                question: "Water enters a vertical cylindrical tank of radius 2 meters at 3 cubic meters per minute. Assuming no water leaves, how fast is the water level rising? Show the relationship and include units.",
                answer: "V = πr²h = 4πh because the radius is constant. Differentiating with respect to time gives dV/dt = 4π(dh/dt). Therefore dh/dt = 3/(4π) meters per minute. Dividing a volume rate by the fixed cross-sectional area gives a height rate."
            ),
            APStudyCard(
                id: "ap-calculus-ab-extrema", unitNumber: 5,
                topic: "A derivative sign change", skill: "Justify an extremum",
                question: "A differentiable function has f′(2) = 0. Its derivative is negative immediately to the left of 2 and positive immediately to the right. What can you conclude about f at 2, and why is f′(2) = 0 alone insufficient?",
                answer: "f has a local minimum at x = 2 because it changes from decreasing to increasing. A zero derivative alone only identifies a critical point: for example, x³ has derivative zero at 0 but keeps increasing through that point."
            ),
            APStudyCard(
                id: "ap-calculus-ab-accumulation", unitNumber: 6,
                topic: "The Fundamental Theorem of Calculus", skill: "Differentiate an accumulation function",
                question: "Let A(x) = ∫ from 1 to x² of (t³ + 2) dt. Find A′(x), explaining why the answer needs more than substituting x² into the integrand.",
                answer: "A′(x) = [(x²)³ + 2] · 2x = 2x(x⁶ + 2). The Fundamental Theorem evaluates the integrand at the upper limit; the chain rule then multiplies by the derivative of that limit, 2x. The integrand is continuous, so the theorem applies."
            ),
            APStudyCard(
                id: "ap-calculus-ab-differential-equation", unitNumber: 7,
                topic: "An initial-value model", skill: "Solve and verify a model",
                question: "A population model satisfies dP/dt = 0.3P and P(0) = 40, with t measured in days. Find P(t) and explain one limitation of using this model for a real population over a long time.",
                answer: "P(t) = 40e^(0.3t). It gives P(0) = 40, and its derivative is 12e^(0.3t) = 0.3P. The model assumes a constant per-capita growth rate and no limiting resources. Real populations may face competition or resource shortages, so exponential growth may not persist."
            ),
            APStudyCard(
                id: "ap-calculus-ab-area", unitNumber: 8,
                topic: "Area between curves", skill: "Set up and evaluate an integral",
                question: "Find the area between y = x and y = x² for 0 ≤ x ≤ 1. Explain how you choose the order of subtraction.",
                answer: "On [0, 1], x ≥ x², so integrate upper minus lower: ∫ from 0 to 1 of (x − x²) dx. Evaluating [x²/2 − x³/3] from 0 to 1 gives 1/6 square units. Reversing the subtraction would give a negative signed integral rather than the area."
            )
        ],
        frameworkURL: URL(string: "https://apcentral.collegeboard.org/courses/ap-calculus-ab")!,
        generatorContext: "Create original study material for AP Calculus AB. Stay within AB limits, derivatives, integrals, differential equations, and their applications. Exclude BC-only topics, including Euler’s method, logistic differential-equation models, series, and advanced integration techniques. Show steps, units where relevant, theorem conditions, and justification. Do not present this as an official exam item or official scoring rubric."
    )

    static let usHistory = APStudyCourse(
        id: "ap-us-history",
        title: "AP U.S. History",
        shortTitle: "APUSH",
        subtitle: "Make a claim. Connect it to the evidence.",
        symbol: "building.columns.fill",
        subject: "History",
        field: "US History",
        units: [
            APStudyUnit(number: 1, title: "Period 1: 1491–1607"),
            APStudyUnit(number: 2, title: "Period 2: 1607–1754"),
            APStudyUnit(number: 3, title: "Period 3: 1754–1800"),
            APStudyUnit(number: 4, title: "Period 4: 1800–1848"),
            APStudyUnit(number: 5, title: "Period 5: 1844–1877"),
            APStudyUnit(number: 6, title: "Period 6: 1865–1898"),
            APStudyUnit(number: 7, title: "Period 7: 1890–1945"),
            APStudyUnit(number: 8, title: "Period 8: 1945–1980"),
            APStudyUnit(number: 9, title: "Period 9: 1980–Present")
        ],
        starterCards: [
            APStudyCard(
                id: "ap-us-history-regional-comparison", unitNumber: 1,
                topic: "Indigenous societies and environment", skill: "Make a qualified comparison",
                question: "Before European colonization, how could access to different food resources help explain differences among Indigenous societies in North America? Make a comparison without treating all societies as the same.",
                answer: "Maize cultivation supported settled agricultural communities in parts of the Southwest, while abundant marine resources supported settled communities on the Pacific Northwest coast. Both could sustain settlements through different food systems. Environment mattered, but trade, technology, and social choices also shaped each society."
            ),
            APStudyCard(
                id: "ap-us-history-sourcing", unitNumber: 2,
                topic: "Reading a colonial source", skill: "Analyze perspective and purpose",
                question: "Imagine a wealthy Virginia tobacco planter writing to British officials in 1700 to request cheaper labor. How could the author’s position and purpose shape the letter? Name another kind of evidence needed for a fuller account.",
                answer: "The planter’s wealth and dependence on labor could lead him to emphasize costs and profits while minimizing workers’ experiences and coercion. The request aims to influence officials, so it is not a neutral description. Court records, labor contracts, and testimony from bound or enslaved people could help test and broaden its claims."
            ),
            APStudyCard(
                id: "ap-us-history-revolution-causation", unitNumber: 3,
                topic: "The road to revolution", skill: "Explain a causal connection",
                question: "Explain how the end of the French and Indian War helped create conflict between Britain and its North American colonists. Connect one policy to the disagreement rather than only listing events.",
                answer: "Britain’s war debt and expanded empire encouraged greater colonial taxation and control. The Stamp Act of 1765 imposed direct taxes that many colonists challenged because they lacked representation in Parliament. Disputes over revenue thus became disputes over political authority and colonial rights."
            ),
            APStudyCard(
                id: "ap-us-history-democracy-limits", unitNumber: 4,
                topic: "Participation and exclusion", skill: "Support a qualified claim",
                question: "Evaluate the claim that the United States became more democratic from 1800 to 1848. Give one development supporting the claim and one qualification.",
                answer: "Removing many property requirements widened voting access for white men, supporting the claim. Yet women and most Black Americans remained excluded from voting, and Native peoples faced dispossession and removal. A stronger claim specifies that participation expanded for some groups while severe exclusions continued."
            ),
            APStudyCard(
                id: "ap-us-history-reconstruction", unitNumber: 5,
                topic: "Reconstruction rights and resistance", skill: "Distinguish change from continuity",
                question: "How can the Reconstruction amendments demonstrate major change while the period also shows limits to that change? Use one constitutional example and one example of resistance.",
                answer: "The Fourteenth Amendment established birthright citizenship and equal protection, a major constitutional change. White supremacist violence and intimidation, including attacks by the Ku Klux Klan, undermined Black political participation. Formal rights expanded, but enforcing those rights met organized resistance."
            ),
            APStudyCard(
                id: "ap-us-history-industrialization", unitNumber: 6,
                topic: "Industrial growth and labor", skill: "Connect cause and consequence",
                question: "Explain how industrial growth after the Civil War could both increase production and intensify labor conflict. Use one concrete historical example to support the second part.",
                answer: "Large factories, new technology, and rail networks increased output and connected markets. Employers’ control over wages and working conditions also produced disputes. The Homestead strike of 1892, a violent conflict involving steelworkers and management, illustrates tensions over union power and the terms of industrial labor."
            ),
            APStudyCard(
                id: "ap-us-history-new-deal", unitNumber: 7,
                topic: "Federal power during the New Deal", skill: "Build an evidence-based argument",
                question: "Support the claim that the New Deal expanded federal responsibility for economic security. Then give a limitation that would make the argument more precise.",
                answer: "The Social Security Act of 1935 created federal old-age benefits and a framework for unemployment insurance, expanding responsibility for economic security. Initial coverage excluded many agricultural and domestic workers, disproportionately affecting Black workers. The expansion was substantial but uneven."
            ),
            APStudyCard(
                id: "ap-us-history-civil-rights", unitNumber: 8,
                topic: "Civil rights strategies", skill: "Compare paths to change",
                question: "Compare one court-based strategy and one mass-action strategy used in the civil rights movement. Explain how they could reinforce each other.",
                answer: "Brown v. Board of Education challenged school segregation through constitutional litigation. The Montgomery bus boycott used collective economic pressure to challenge transit segregation. Court decisions could establish legal protections while organized protest built pressure for implementation and further action; neither guaranteed immediate compliance."
            ),
            APStudyCard(
                id: "ap-us-history-economic-change", unitNumber: 9,
                topic: "Technology, trade, and work", skill: "Weigh multiple causes",
                question: "A claim says that all U.S. manufacturing job losses after 1980 were caused by international trade. Explain why this is too broad and identify evidence that could help assess the claim.",
                answer: "Trade and relocation affected manufacturing jobs, but automation, productivity changes, and shifts in demand also mattered. Compare employment, output, productivity, and import data across industries and regions over time. A single national trend cannot isolate one cause or show that its effect was identical everywhere."
            )
        ],
        frameworkURL: URL(string: "https://apcentral.collegeboard.org/courses/ap-united-states-history")!,
        generatorContext: "Create original study material for AP U.S. History. Practice contextualization, sourcing, comparison, causation, continuity and change, and claims supported by specific historical evidence. Label invented source scenarios as hypothetical; never fabricate primary-source quotations. Use nuanced explanations. Do not present this as an official exam item or official scoring rubric."
    )
}
