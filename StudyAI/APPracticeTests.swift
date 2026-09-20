import Foundation

struct APTestQuestion: Identifiable, Equatable, Codable {
    let id: String
    let unitNumber: Int
    let prompt: String
    let options: [String]
    let correctOptionIndex: Int
    let explanation: String
}

struct APPracticeTest: Identifiable, Equatable, Codable {
    let id: String
    let title: String
    let courseID: String
    let summary: String
    let questions: [APTestQuestion]
}

/// An untimed, explicit-submit round. Results remain unavailable until submission.
/// Unanswered questions count as missed; empty tests cannot be submitted.
struct APTestSession: Codable, Equatable {
    private let originalQuestions: [APTestQuestion]
    private(set) var questions: [APTestQuestion]
    private(set) var currentIndex = 0
    private(set) var selectedAnswers: [String: Int] = [:]
    private(set) var isSubmitted = false

    init(test: APPracticeTest) {
        originalQuestions = test.questions
        questions = test.questions
    }

    func hasOriginalQuestions(of test: APPracticeTest) -> Bool { originalQuestions == test.questions }

    var currentQuestion: APTestQuestion? {
        questions.indices.contains(currentIndex) ? questions[currentIndex] : nil
    }
    var answeredCount: Int { selectedAnswers.count }
    var unansweredCount: Int { questions.count - answeredCount }
    var score: Int? {
        guard isSubmitted else { return nil }
        return questions.filter { selectedAnswers[$0.id] == $0.correctOptionIndex }.count
    }
    var missedQuestions: [APTestQuestion] {
        guard isSubmitted else { return [] }
        return questions.filter { selectedAnswers[$0.id] != $0.correctOptionIndex }
    }

    mutating func select(optionIndex: Int, forQuestionID questionID: String) {
        guard !isSubmitted, let question = questions.first(where: { $0.id == questionID }),
              question.options.indices.contains(optionIndex) else { return }
        selectedAnswers[questionID] = optionIndex
    }

    mutating func go(to index: Int) {
        guard questions.indices.contains(index) else { return }
        currentIndex = index
    }

    @discardableResult
    mutating func submit() -> Bool {
        guard !isSubmitted, !questions.isEmpty else { return false }
        isSubmitted = true
        return true
    }

    func isCorrect(questionID: String) -> Bool? {
        guard isSubmitted, let question = questions.first(where: { $0.id == questionID }) else { return nil }
        return selectedAnswers[questionID] == question.correctOptionIndex
    }

    mutating func reset() {
        beginRound(with: originalQuestions)
    }

    @discardableResult
    mutating func retakeMissed() -> Bool {
        guard isSubmitted, !missedQuestions.isEmpty else { return false }
        beginRound(with: missedQuestions)
        return true
    }

    private mutating func beginRound(with questions: [APTestQuestion]) {
        self.questions = questions
        currentIndex = 0
        selectedAnswers = [:]
        isSubmitted = false
    }
}

/// Independently authored questions, with unit mappings from the official course
/// framework links in APStudyCatalog (checked September 19, 2026). The examples
/// below are not copied exam items, and these short rounds are not full exams.
enum APPracticeTestCatalog {
    static let practiceNotice = "Original, untimed practice by AIcademy. These mini-tests do not reproduce official AP exams or predict an AP score."

    static func tests(forCourseID courseID: String) -> [APPracticeTest] {
        tests.filter { $0.courseID == courseID }
    }

    static let tests: [APPracticeTest] = [
        APPracticeTest(
            id: "ap-biology-cells-check", title: "Cells in action", courseID: "ap-biology",
            summary: "Connect chemistry, membranes, energy, signaling, and cell division.",
            questions: [
                APTestQuestion(
                    id: "ap-biology-test-water-heat", unitNumber: 1,
                    prompt: "Under comparable heating, a pond changes temperature more slowly than nearby dry sand. Which property of water best explains its resistance to temperature change?",
                    options: [
                        "Water has a low specific heat, so little energy is needed to warm it.",
                        "Hydrogen bonding contributes to water’s high specific heat.",
                        "The oxygen–hydrogen covalent bonds break whenever liquid water warms.",
                        "Water molecules stop moving when their temperature stays nearly constant."
                    ], correctOptionIndex: 1,
                    explanation: "Hydrogen bonding contributes to water’s high specific heat: relatively much energy is needed to raise its temperature. Water molecules continue moving, and ordinary warming does not require breaking the covalent bonds within each molecule."
                ),
                APTestQuestion(
                    id: "ap-biology-test-osmosis", unitNumber: 2,
                    prompt: "A membrane bag contains 0.20 M sucrose and is placed in 0.05 M sucrose. The membrane passes water but not sucrose. With equal initial pressure and temperature, what is the initial net movement?",
                    options: [
                        "Water moves out because the bag contains more sucrose.",
                        "Sucrose moves into the bag until both concentrations are equal.",
                        "Water moves into the bag toward its lower water potential.",
                        "There is no net water movement because water cannot cross this membrane."
                    ], correctOptionIndex: 2,
                    explanation: "At equal pressure, the more concentrated sucrose solution has lower water potential. Water initially enters the bag by osmosis. Sucrose cannot cross this membrane, and later pressure changes may affect the final balance."
                ),
                APTestQuestion(
                    id: "ap-biology-test-electron-transport", unitNumber: 3,
                    prompt: "A chemical stops electron transport in a mitochondrion while oxygen remains available. Which effect most directly explains the expected decrease in ATP production by ATP synthase?",
                    options: [
                        "Reduced proton pumping weakens the gradient that powers ATP synthase.",
                        "Oxygen immediately replaces ATP as the cell’s energy-transfer molecule.",
                        "The chemical makes the inner mitochondrial membrane disappear.",
                        "Ribosomes stop producing glucose for ATP synthase."
                    ], correctOptionIndex: 0,
                    explanation: "Electron transport helps pump protons across the inner mitochondrial membrane. Inhibiting it weakens the electrochemical gradient, reducing the energy available to drive ATP synthase. Oxygen being present does not restore a blocked electron-transport pathway."
                ),
                APTestQuestion(
                    id: "ap-biology-test-signal-bypass", unitNumber: 4,
                    prompt: "A cell fails to respond to a hormone. Adding the pathway’s second messenger directly restores the response. Which location of a defect is best supported by this result?",
                    options: [
                        "Only the final response machinery, downstream of the second messenger.",
                        "At the receptor or a step upstream of second-messenger production.",
                        "All stages of the pathway must be permanently inactive.",
                        "The hormone must have changed the cell’s chromosome number."
                    ], correctOptionIndex: 1,
                    explanation: "Supplying the second messenger bypasses earlier steps and restores a response, supporting a defect before that messenger is produced. The result does not identify one exact protein, but it shows that enough downstream machinery remains functional."
                ),
                APTestQuestion(
                    id: "ap-biology-test-meiosis-one", unitNumber: 5,
                    prompt: "A diploid cell has 2n = 6. After normal meiosis I and cytokinesis, what does each daughter cell contain, counting chromosomes by their centromeres?",
                    options: [
                        "Six chromosomes, each with one chromatid.",
                        "Three chromosomes, each with one chromatid.",
                        "Six chromosomes, each with two sister chromatids.",
                        "Three chromosomes, each with two sister chromatids."
                    ], correctOptionIndex: 3,
                    explanation: "Meiosis I separates homologous chromosomes, reducing the chromosome number from six to three per daughter cell. Sister chromatids remain joined at this stage; they normally separate during meiosis II."
                )
            ]
        ),
        APPracticeTest(
            id: "ap-biology-populations-check", title: "Genes to ecosystems", courseID: "ap-biology",
            summary: "Use models and evidence to reason about regulation, evolution, and ecology.",
            questions: [
                APTestQuestion(
                    id: "ap-biology-test-operon-regulation", unitNumber: 6,
                    prompt: "In a bacterial operon, a small molecule activates a repressor that binds the operator. The molecule is added, and RNA from the operon decreases. Which explanation best fits this model?",
                    options: [
                        "The coding sequence must have been deleted from every cell.",
                        "The ribosomes copied the small molecule into the DNA.",
                        "The repressor immediately changed the amino acid sequence of existing proteins.",
                        "Repressor binding reduced transcription without requiring a change in the coding sequence."
                    ], correctOptionIndex: 3,
                    explanation: "In the stated model, the activated repressor restricts transcription at the operon. Less RNA can therefore be produced even when the DNA coding sequence is unchanged. Regulation changes gene expression rather than necessarily changing the gene itself."
                ),
                APTestQuestion(
                    id: "ap-biology-test-hardy-weinberg", unitNumber: 7,
                    prompt: "In a population in Hardy–Weinberg equilibrium, 9% of individuals are homozygous recessive at a two-allele locus. What proportion is expected to be heterozygous?",
                    options: ["9%", "42%", "49%", "70%"], correctOptionIndex: 1,
                    explanation: "q² = 0.09, so q = 0.3 and p = 0.7. The heterozygous proportion is 2pq = 2(0.7)(0.3) = 0.42, or 42%. The recessive phenotype frequency is not the same as the recessive allele frequency."
                ),
                APTestQuestion(
                    id: "ap-biology-test-founder-sampling", unitNumber: 7,
                    prompt: "Ten randomly sampled birds establish an isolated island population. A neutral allele is much more common in those founders than in the source population. Which explanation is best supported without evidence of a fitness difference?",
                    options: [
                        "The island caused each bird to acquire the allele because it was needed.",
                        "Natural selection must favor that allele in every environment.",
                        "Chance sampling produced a founder effect, a form of genetic drift.",
                        "The source population and island must have identical allele frequencies."
                    ], correctOptionIndex: 2,
                    explanation: "A small founding sample can carry allele frequencies different from those of its source just by chance. This is a founder effect. A frequency difference alone does not establish that the allele improves survival or reproduction."
                ),
                APTestQuestion(
                    id: "ap-biology-test-energy-transfer", unitNumber: 8,
                    prompt: "In a simplified food-chain model, producers store 10,000 kJ of energy and exactly 10% transfers to each next trophic level. How much reaches the secondary consumers?",
                    options: ["100 kJ", "1,000 kJ", "10,000 kJ", "10 kJ"], correctOptionIndex: 0,
                    explanation: "Primary consumers receive 1,000 kJ, and secondary consumers receive 10% of that: 100 kJ. Two transfers occur. The fixed 10% is an assumption of this model; real transfer efficiencies can differ."
                ),
                APTestQuestion(
                    id: "ap-biology-test-nitrate-experiment", unitNumber: 8,
                    prompt: "Eight similar tanks are randomly assigned to two groups. Four receive nitrate and four receive the same volume of plain water. Light and temperature are matched. Algal mass is consistently higher in the nitrate group. Which conclusion is best supported?",
                    options: [
                        "Every lake will respond identically to nitrate regardless of its conditions.",
                        "The algae in the control group received more light.",
                        "Nitrate permanently increases the number of species in every ecosystem.",
                        "Adding nitrate increased algal growth under the conditions tested."
                    ], correctOptionIndex: 3,
                    explanation: "Random assignment, a control treatment, replication, and matched conditions support attributing the difference to nitrate in this experiment. They do not establish identical effects in all ecosystems or prove an increase in species diversity."
                )
            ]
        ),
        APPracticeTest(
            id: "ap-calculus-ab-derivatives-check", title: "Limits & derivatives", courseID: "ap-calculus-ab",
            summary: "Check theorem conditions, differentiation rules, and rates with units.",
            questions: [
                APTestQuestion(
                    id: "ap-calculus-ab-test-intermediate-value", unitNumber: 1,
                    prompt: "A function f is continuous on [1, 5], with f(1) = −3 and f(5) = 1. Which statement is guaranteed by the Intermediate Value Theorem?",
                    options: [
                        "f has exactly one zero in (1, 5).",
                        "f is increasing at every point of [1, 5].",
                        "There is at least one c in (1, 5) for which f(c) = 0.",
                        "The zero must occur at the midpoint, c = 3."
                    ], correctOptionIndex: 2,
                    explanation: "Zero lies between the endpoint values, and continuity guarantees that f takes that value somewhere between the endpoints. The theorem does not establish uniqueness, monotonicity, or the location of the zero."
                ),
                APTestQuestion(
                    id: "ap-calculus-ab-test-product-rule", unitNumber: 2,
                    prompt: "Let f(x) = (x² + 1) sin x, with x measured in radians. What is f′(0)?",
                    options: ["0", "1", "2", "−1"], correctOptionIndex: 1,
                    explanation: "The product rule gives f′(x) = 2x sin x + (x² + 1) cos x. At zero, the first term is zero and the second is 1 · 1, giving f′(0) = 1."
                ),
                APTestQuestion(
                    id: "ap-calculus-ab-test-implicit-circle", unitNumber: 3,
                    prompt: "For the curve x² + y² = 25, what is dy/dx at the point (3, 4)?",
                    options: ["−3/4", "3/4", "−4/3", "0"], correctOptionIndex: 0,
                    explanation: "Implicit differentiation gives 2x + 2y(dy/dx) = 0, so dy/dx = −x/y. Substituting (3, 4) gives −3/4. Differentiating y² requires the factor dy/dx."
                ),
                APTestQuestion(
                    id: "ap-calculus-ab-test-sphere-rate", unitNumber: 4,
                    prompt: "A sphere’s radius increases at 2 cm/s. When its radius is 3 cm, how fast is its volume increasing? Use V = (4/3)πr³.",
                    options: ["18π cm³/s", "24π cm³/s", "36π cm³/s", "72π cm³/s"], correctOptionIndex: 3,
                    explanation: "Differentiate with respect to time: dV/dt = 4πr²(dr/dt). At r = 3 and dr/dt = 2, this is 4π(9)(2) = 72π cm³/s. The changing radius contributes the factor dr/dt."
                ),
                APTestQuestion(
                    id: "ap-calculus-ab-test-mean-value", unitNumber: 5,
                    prompt: "For f(x) = x² on [1, 5], which value of c satisfies the Mean Value Theorem’s conclusion f′(c) = [f(5) − f(1)]/(5 − 1)?",
                    options: ["2", "5/2", "3", "6"], correctOptionIndex: 2,
                    explanation: "The average rate is (25 − 1)/4 = 6. Since f′(c) = 2c, the matching point is c = 3. The polynomial is continuous on [1, 5] and differentiable on (1, 5), so the theorem’s hypotheses hold."
                )
            ]
        ),
        APPracticeTest(
            id: "ap-calculus-ab-integrals-check", title: "Integrals & models", courseID: "ap-calculus-ab",
            summary: "Interpret accumulated change, reason about differential equations, and set up volume.",
            questions: [
                APTestQuestion(
                    id: "ap-calculus-ab-test-trapezoids", unitNumber: 6,
                    prompt: "A table gives f(0) = 2, f(1) = 4, and f(3) = 0. Using trapezoids on [0, 1] and [1, 3], what is the approximation to ∫ from 0 to 3 of f(x) dx?",
                    options: ["4", "7", "8", "10"], correctOptionIndex: 1,
                    explanation: "Use each interval’s own width: (1)(2 + 4)/2 + (2)(4 + 0)/2 = 3 + 4 = 7. Treating the two intervals as equal width would give the wrong approximation."
                ),
                APTestQuestion(
                    id: "ap-calculus-ab-test-displacement", unitNumber: 6,
                    prompt: "A particle’s velocity is v(t) = 2t − 4 meters per second for 0 ≤ t ≤ 3. What is its displacement over this interval?",
                    options: ["−3 meters", "3 meters", "5 meters", "9 meters"], correctOptionIndex: 0,
                    explanation: "Displacement is the signed integral of velocity: [t² − 4t] from 0 to 3 = 9 − 12 = −3 meters. Total distance would instead integrate |v(t)| and equals 5 meters."
                ),
                APTestQuestion(
                    id: "ap-calculus-ab-test-slope-field", unitNumber: 7,
                    prompt: "A slope field represents dy/dx = x − y. Which statement describes both its horizontal segments and the solution through (0, 1)?",
                    options: [
                        "Segments are horizontal along y = x, and the solution is increasing at (0, 1).",
                        "Segments are horizontal along y = −x, and the solution is decreasing at (0, 1).",
                        "Every segment in the field has slope −1.",
                        "Segments are horizontal along y = x, and the solution is decreasing at (0, 1)."
                    ], correctOptionIndex: 3,
                    explanation: "A horizontal segment has slope zero, so x − y = 0 gives y = x. At (0, 1), dy/dx = 0 − 1 = −1, so that solution is decreasing there. The slope depends on both coordinates and is not −1 everywhere."
                ),
                APTestQuestion(
                    id: "ap-calculus-ab-test-particular-solution", unitNumber: 7,
                    prompt: "Which function satisfies both dy/dx = 2xy and the initial condition y(0) = 3?",
                    options: ["y = 3e^(2x)", "y = e^(x²) + 2", "y = 3e^(x²)", "y = 3 + x²"], correctOptionIndex: 2,
                    explanation: "Separating variables gives dy/y = 2x dx, so the positive solution has the form y = Ce^(x²). The initial condition gives C = 3. Its derivative is 6xe^(x²), which equals 2xy. Each distractor has the stated initial value but fails the differential equation in general."
                ),
                APTestQuestion(
                    id: "ap-calculus-ab-test-square-sections", unitNumber: 8,
                    prompt: "A solid has a base bounded by y = √x, the x-axis, and x = 4. Cross sections perpendicular to the x-axis are squares whose sides lie in the base. What is the volume?",
                    options: ["8 cubic units", "16 cubic units", "4 cubic units", "32 cubic units"], correctOptionIndex: 0,
                    explanation: "The base begins at x = 0. At position x, each square has side √x and area x. Therefore the volume is ∫ from 0 to 4 of x dx = [x²/2] from 0 to 4 = 8 cubic units."
                )
            ]
        ),
        APPracticeTest(
            id: "ap-us-history-foundations-check", title: "Sources & turning points", courseID: "ap-us-history",
            summary: "Connect evidence, perspective, institutions, and change through the Civil War.",
            questions: [
                APTestQuestion(
                    id: "ap-us-history-test-food-exchange", unitNumber: 1,
                    prompt: "A historian argues that crops from the Americas contributed to population growth in parts of Afro-Eurasia after 1500. Which evidence most directly supports that argument?",
                    options: [
                        "The adoption of maize and potatoes as food crops in parts of Africa and Eurasia.",
                        "The introduction of European horses into North America.",
                        "The spread of smallpox among Indigenous peoples in the Americas.",
                        "The expansion of wheat cultivation by European settlers in the Caribbean."
                    ], correctOptionIndex: 0,
                    explanation: "Maize and potatoes originated in the Americas and became important food crops elsewhere through the Columbian Exchange. Their adoption directly supports an argument about American crops affecting Afro-Eurasian food supplies. The other examples concern different directions or aspects of that exchange."
                ),
                APTestQuestion(
                    id: "ap-us-history-test-promotional-source", unitNumber: 2,
                    prompt: "Consider a hypothetical pamphlet commissioned by a Virginia investor in 1620. It emphasizes profitable tobacco farming and omits disease and harsh labor. Which evidence would best help evaluate its selective portrayal?",
                    options: [
                        "Another advertisement paid for by the same investor and repeating the same claims.",
                        "A political speech about western settlement delivered two centuries later.",
                        "Contemporary colonists’ accounts and records documenting mortality and working conditions.",
                        "A map showing Virginia’s location but no information about life there."
                    ], correctOptionIndex: 2,
                    explanation: "Independent, contemporary evidence about health and labor can test what the promotional source leaves out. The investor’s economic interest and intended audience help explain the pamphlet’s emphasis. Neither a repeated advertisement nor a map alone supplies the missing evidence."
                ),
                APTestQuestion(
                    id: "ap-us-history-test-federal-taxation", unitNumber: 3,
                    prompt: "Critics of the Articles of Confederation argued that relying on state contributions left the national government financially weak. Which constitutional provision most directly addressed that concern?",
                    options: [
                        "Requiring unanimous state approval for every ordinary federal law.",
                        "Giving Congress the power to levy and collect taxes.",
                        "Giving states sole authority over interstate commerce.",
                        "Allowing each state to issue its own national currency."
                    ], correctOptionIndex: 1,
                    explanation: "The Constitution gave Congress taxing authority, providing a source of national revenue beyond requests for state contributions. This strengthened federal capacity compared with the Articles. The other options either preserve weaknesses or do not describe the constitutional solution."
                ),
                APTestQuestion(
                    id: "ap-us-history-test-market-connections", unitNumber: 4,
                    prompt: "Transportation improvements such as the Erie Canal reduced freight costs in the early nineteenth century. Which development best explains their contribution to the market revolution?",
                    options: [
                        "They made commercial exchange between regions less practical.",
                        "They ended regional specialization by making every household self-sufficient.",
                        "They eliminated the use of wage labor throughout the economy.",
                        "They helped producers sell goods to distant urban and regional markets."
                    ], correctOptionIndex: 3,
                    explanation: "Lower transport costs connected producers and consumers over greater distances, encouraging commercial farming and regional specialization. This helped integrate markets; it did not make households more isolated or remove wage labor."
                ),
                APTestQuestion(
                    id: "ap-us-history-test-emancipation-scope", unitNumber: 5,
                    prompt: "Which comparison accurately distinguishes the Emancipation Proclamation from the Thirteenth Amendment?",
                    options: [
                        "Both immediately granted citizenship and voting rights to all formerly enslaved people.",
                        "The proclamation abolished slavery in every state, while the amendment restored it in border states.",
                        "The proclamation applied to designated areas in rebellion; the amendment abolished slavery nationwide, except as punishment for a crime after conviction.",
                        "The amendment applied only to Confederate territory, while the proclamation amended the Constitution."
                    ], correctOptionIndex: 2,
                    explanation: "The wartime proclamation targeted designated areas in rebellion and did not abolish slavery everywhere in the Union. Ratification of the Thirteenth Amendment in 1865 established nationwide abolition, with its stated punishment exception. Citizenship and voting rights were addressed separately."
                )
            ]
        ),
        APPracticeTest(
            id: "ap-us-history-change-check", title: "Power & change", courseID: "ap-us-history",
            summary: "Analyze business, expansion, civil rights, culture, and the role of government.",
            questions: [
                APTestQuestion(
                    id: "ap-us-history-test-vertical-integration", unitNumber: 6,
                    prompt: "A late-nineteenth-century steel company acquires ore mines, transport routes, and mills. How would this strategy most directly help the company?",
                    options: [
                        "By replacing its commercial operations with a workers’ cooperative.",
                        "By giving it control over multiple stages of production and supply.",
                        "By preventing it from influencing production costs.",
                        "By limiting it to selling raw ore while other firms make its steel."
                    ], correctOptionIndex: 1,
                    explanation: "Owning successive stages of production and distribution is vertical integration. It can give a firm more control over supply, coordination, and costs. Buying only competing steel mills would instead be an example of horizontal integration."
                ),
                APTestQuestion(
                    id: "ap-us-history-test-annexation-debate", unitNumber: 7,
                    prompt: "Imagine a critic of annexing the Philippines in 1899 arguing that governing people without their consent contradicts American ideals. Which development most directly explains the context of that argument?",
                    options: [
                        "The settlement of the Oregon boundary dispute in 1846.",
                        "The beginning of the Korean War in 1950.",
                        "The creation of a national bank in the early republic.",
                        "U.S. acquisition of overseas territories following the Spanish–American War."
                    ], correctOptionIndex: 3,
                    explanation: "The Spanish–American War and the resulting acquisition of overseas territories intensified debates over imperialism, citizenship, and self-government. The hypothetical argument expresses an anti-imperialist concern connected to that expansion."
                ),
                APTestQuestion(
                    id: "ap-us-history-test-cold-war-rights", unitNumber: 8,
                    prompt: "During the Cold War, civil rights advocates argued that racial discrimination damaged U.S. claims to lead the free world. What was a strategic purpose of connecting those issues?",
                    options: [
                        "To show that foreign audiences could never influence federal policy.",
                        "To argue that segregation was essential to democratic credibility.",
                        "To increase pressure for civil rights action by highlighting the gap between U.S. ideals and practices.",
                        "To establish that racial inequality had ended when World War II ended."
                    ], correctOptionIndex: 2,
                    explanation: "Linking domestic discrimination to international credibility could pressure federal leaders to address civil rights. The argument used the Cold War’s competition over political ideals; it did not claim that discrimination had already disappeared."
                ),
                APTestQuestion(
                    id: "ap-us-history-test-conservative-limits", unitNumber: 9,
                    prompt: "A student claims that the rise of conservatism after 1980 reduced every area of federal activity. Which evidence most directly qualifies that claim?",
                    options: [
                        "Increases in defense spending during Ronald Reagan’s presidency.",
                        "Support for reducing some federal regulations.",
                        "Cuts to individual income-tax rates.",
                        "Campaign rhetoric favoring a smaller domestic government."
                    ], correctOptionIndex: 0,
                    explanation: "Expanded defense spending shows that an agenda favoring less government in some domestic areas did not shrink every federal role. The other examples may support aspects of conservative policy, but they do not directly challenge the claim’s sweeping scope."
                ),
                APTestQuestion(
                    id: "ap-us-history-test-gender-sources", unitNumber: 8,
                    prompt: "A historian compares wartime recruitment posters aimed at women with postwar advertisements emphasizing homemaking. Which argument is best supported by those sources alone?",
                    options: [
                        "Every woman immediately left paid work after the war.",
                        "Public messages about women’s roles shifted with wartime and postwar priorities.",
                        "Federal law prohibited all married women from working after 1945.",
                        "All women agreed with the roles depicted in the advertisements."
                    ], correctOptionIndex: 1,
                    explanation: "The sources support an argument about changing public messages and expectations. Advertisements and posters do not by themselves prove how all women behaved, what all women believed, or that a universal legal ban existed. Further evidence is needed to assess lived experience."
                )
            ]
        )
    ]
}
