import Foundation

/// The selected systems in the introductory anatomy experience, not a complete atlas.
public enum AnatomySystem: String, CaseIterable, Identifiable, Sendable {
    case all, nervous, respiratory, cardiovascular, digestive, urinary

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .all: "All systems"
        case .nervous: "Nervous"
        case .respiratory: "Respiratory"
        case .cardiovascular: "Cardiovascular"
        case .digestive: "Digestive"
        case .urinary: "Urinary"
        }
    }

    public var symbol: String {
        switch self {
        case .all: "figure.stand"
        case .nervous: "brain.head.profile"
        case .respiratory: "lungs.fill"
        case .cardiovascular: "heart.fill"
        case .digestive: "fork.knife"
        case .urinary: "drop.fill"
        }
    }
}

/// Left and right refer to the represented person's own sides, in every view.
public enum AnatomyPart: String, CaseIterable, Identifiable, Sendable {
    case brain, trachea, leftLung, rightLung, heart, liver, stomach
    case smallIntestine, largeIntestine, leftKidney, rightKidney, bladder

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .brain: "Brain"
        case .trachea: "Trachea"
        case .leftLung: "Left lung"
        case .rightLung: "Right lung"
        case .heart: "Heart"
        case .liver: "Liver"
        case .stomach: "Stomach"
        case .smallIntestine: "Small intestine"
        case .largeIntestine: "Large intestine"
        case .leftKidney: "Left kidney"
        case .rightKidney: "Right kidney"
        case .bladder: "Urinary bladder"
        }
    }

    public var system: AnatomySystem {
        switch self {
        case .brain: .nervous
        case .trachea, .leftLung, .rightLung: .respiratory
        case .heart: .cardiovascular
        case .liver, .stomach, .smallIntestine, .largeIntestine: .digestive
        case .leftKidney, .rightKidney, .bladder: .urinary
        }
    }

    public var location: String {
        switch self {
        case .brain: "Inside the skull, above the spinal cord."
        case .trachea: "Runs from the neck into the chest, in front of the esophagus."
        case .leftLung: "On the person's left side of the chest, above the diaphragm."
        case .rightLung: "On the person's right side of the chest, above the diaphragm."
        case .heart: "Between the lungs and behind the breastbone, with its pointed tip angled toward the person's left."
        case .liver: "Mostly in the person's upper right abdomen, just below the diaphragm."
        case .stomach: "Mostly in the person's upper left abdomen, below the diaphragm."
        case .smallIntestine: "Coils through the abdomen, between the stomach and large intestine."
        case .largeIntestine: "Frames much of the small intestine and continues into the pelvis."
        case .leftKidney: "On the person's left, toward the back of the abdomen beside the spine."
        case .rightKidney: "On the person's right, toward the back of the abdomen beside the spine."
        case .bladder: "In the pelvis, behind the pubic bone."
        }
    }

    public var function: String {
        switch self {
        case .brain: "Processes sensory information, supports thought and memory, and helps coordinate movement and internal regulation."
        case .trachea: "Conducts air toward and away from the lungs. It is an airway, not the main site of gas exchange."
        case .leftLung, .rightLung: "Exchanges gases: oxygen enters the blood and carbon dioxide leaves it across the walls of tiny air sacs called alveoli."
        case .heart: "Pumps blood through two linked circuits: one serving the lungs and one serving the rest of the body."
        case .liver: "Makes bile to help digest fats and processes nutrients arriving from the digestive tract."
        case .stomach: "Stores and churns food, mixing it with acid and enzymes to begin substantial protein digestion."
        case .smallIntestine: "Completes much of digestion and absorbs most nutrients into the blood or lymph."
        case .largeIntestine: "Absorbs remaining water and salts, helping turn digestive residue into feces."
        case .leftKidney, .rightKidney: "Filters blood plasma and adjusts the filtrate, returning useful substances to the blood while forming urine."
        case .bladder: "Temporarily stores urine until it leaves the body."
        }
    }

    public var connection: String {
        switch self {
        case .brain: "The brainstem connects with the spinal cord; nerves carry information between the central nervous system and the body."
        case .trachea: "Splits into a right and a left main bronchus, which lead into the lungs."
        case .leftLung: "The left main bronchus brings air in; pulmonary blood vessels link this lung with the heart."
        case .rightLung: "The right main bronchus brings air in; pulmonary blood vessels link this lung with the heart."
        case .heart: "The right ventricle sends blood toward the lungs. The left ventricle sends blood into the aorta toward the body."
        case .liver: "Bile reaches the small intestine through ducts. The gallbladder stores and concentrates bile between meals."
        case .stomach: "Receives swallowed food through the esophagus and releases mixed contents into the duodenum, the first small-intestine segment."
        case .smallIntestine: "Receives stomach contents; its final segment, the ileum, leads into the large intestine."
        case .largeIntestine: "Receives residue from the small intestine; the rectum holds feces before passage through the anus."
        case .leftKidney: "Urine drains through the left ureter to the bladder. Blood reaches the kidney through its renal artery."
        case .rightKidney: "Urine drains through the right ureter to the bladder. Blood reaches the kidney through its renal artery."
        case .bladder: "Two ureters deliver urine from the kidneys; the urethra carries urine out of the bladder."
        }
    }

    public var fact: String {
        switch self {
        case .brain: "The cerebellum helps compare intended movement with sensory feedback, supporting coordination."
        case .trachea: "C-shaped cartilage supports the airway while its flexible back sits beside the esophagus."
        case .leftLung: "Usually has two lobes and a cardiac notch that makes room for the heart."
        case .rightLung: "Usually has three lobes. The two lungs are not mirror copies."
        case .heart: "Four chambers divide the work: two atria receive blood and two ventricles pump it onward."
        case .liver: "Food does not travel through the liver. It is an accessory digestive organ."
        case .stomach: "The stomach mixes a meal into chyme; most nutrient absorption happens later, in the small intestine."
        case .smallIntestine: "Folds, villi, and microvilli provide a large surface for absorption."
        case .largeIntestine: "“Large” describes its wider diameter, not a greater length than the small intestine."
        case .leftKidney: "Microscopic units called nephrons do much of the kidney's filtering and processing work."
        case .rightKidney: "Usually sits a little lower than the left kidney because of the liver above it."
        case .bladder: "Its muscular wall stretches as urine collects and contracts during emptying."
        }
    }

    public var sourceIDs: [String] {
        switch self {
        case .brain: ["central-nervous-system"]
        case .trachea: ["respiratory-structures"]
        case .leftLung, .rightLung: ["lungs", "respiratory-structures", "anatomical-terms"]
        case .heart: ["heart-anatomy"]
        case .liver: ["accessory-digestion"]
        case .stomach: ["stomach", "anatomical-terms"]
        case .smallIntestine, .largeIntestine: ["intestines", "digestive-overview"]
        case .leftKidney, .rightKidney: ["kidney-anatomy", "nephrons", "urine-transport"]
        case .bladder: ["urine-transport"]
        }
    }
}

public struct AnatomySource: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let url: URL
}

public struct AnatomyQuestion: Identifiable, Sendable {
    public let id: String
    public let prompt: String
    public let options: [String]
    public let correctIndex: Int
    public let explanation: String
    public let part: AnatomyPart
}

public enum AnatomyCatalog {
    public static let modelNote = "Selected organs in a stylized teaching model. Shapes, proportions, colors, and connections are simplified; this is not a complete anatomical atlas. Some connecting structures are omitted; this model does not show complete flow pathways. Left and right always mean the person's own sides. In the front view, their left appears on your right. Actual anatomy varies between people."

    // Original concise explanations and practice items, checked against these publisher
    // references on 2026-10-17. No textbook figures or extended passages are reproduced.
    public static let sources: [AnatomySource] = [
        source("anatomical-terms", "1.6 Anatomical Terminology", "1-6-anatomical-terminology"),
        source("central-nervous-system", "13.2 The Central Nervous System", "13-2-the-central-nervous-system"),
        source("heart-anatomy", "19.1 Heart Anatomy", "19-1-heart-anatomy"),
        source("respiratory-structures", "22.1 Organs and Structures of the Respiratory System", "22-1-organs-and-structures-of-the-respiratory-system"),
        source("lungs", "22.2 The Lungs", "22-2-the-lungs"),
        source("digestive-overview", "23.1 Overview of the Digestive System", "23-1-overview-of-the-digestive-system"),
        source("stomach", "23.4 The Stomach", "23-4-the-stomach"),
        source("intestines", "23.5 The Small and Large Intestines", "23-5-the-small-and-large-intestines"),
        source("accessory-digestion", "23.6 Accessory Organs in Digestion", "23-6-accessory-organs-in-digestion-the-liver-pancreas-and-gallbladder"),
        source("urine-transport", "25.2 Gross Anatomy of Urine Transport", "25-2-gross-anatomy-of-urine-transport"),
        source("kidney-anatomy", "25.3 Gross Anatomy of the Kidney", "25-3-gross-anatomy-of-the-kidney"),
        source("nephrons", "25.4 Microscopic Anatomy of the Kidney", "25-4-microscopic-anatomy-of-the-kidney")
    ]

    public static let questions: [AnatomyQuestion] = [
        AnatomyQuestion(
            id: "brain-coordination", prompt: "Which brain region helps coordinate movement using sensory feedback?",
            options: ["Cerebellum", "Hypothalamus", "Occipital cortex", "Thalamus"], correctIndex: 0,
            explanation: "The cerebellum compares movement-related signals with sensory feedback. It is one part of the brain's wider movement network.", part: .brain
        ),
        AnatomyQuestion(
            id: "trachea-air-route", prompt: "What comes immediately after the trachea along the route into the lungs?",
            options: ["Bronchioles", "Main bronchi", "Alveoli", "Alveolar ducts"], correctIndex: 1,
            explanation: "The trachea first branches into the right and left main bronchi. Smaller branching airways follow inside each lung.", part: .trachea
        ),
        AnatomyQuestion(
            id: "left-lung-lobes", prompt: "How many lobes does the left lung usually have?",
            options: ["One", "Three", "Two", "Four"], correctIndex: 2,
            explanation: "The left lung usually has two lobes. Its cardiac notch accommodates part of the heart.", part: .leftLung
        ),
        AnatomyQuestion(
            id: "right-lung-gas-exchange", prompt: "Where does most gas exchange occur within the lungs?",
            options: ["In the main bronchi", "Across the outer ribs", "Inside the trachea", "Across alveolar walls next to capillaries"], correctIndex: 3,
            explanation: "The thin alveolar barrier allows oxygen and carbon dioxide to move between air and nearby blood. Larger airways mainly conduct air.", part: .rightLung
        ),
        AnatomyQuestion(
            id: "heart-lung-circuit", prompt: "Which chamber pumps blood toward the lungs?",
            options: ["Right ventricle", "Left ventricle", "Left atrium", "Right atrium"], correctIndex: 0,
            explanation: "The right ventricle supplies the pulmonary circuit. After gas exchange, blood returns to the left atrium.", part: .heart
        ),
        AnatomyQuestion(
            id: "liver-bile", prompt: "Which statement correctly connects the liver with digestion?",
            options: ["Food passes through the liver after the stomach.", "The liver makes bile that helps with fat digestion.", "The liver stores urine before excretion.", "The liver absorbs oxygen directly from inhaled air."], correctIndex: 1,
            explanation: "The liver makes bile, delivered through ducts to the small intestine. The gallbladder can store and concentrate it.", part: .liver
        ),
        AnatomyQuestion(
            id: "stomach-mixing", prompt: "What is a major job of the stomach?",
            options: ["Filtering blood to form urine", "Exchanging oxygen with blood", "Mixing food with acid and enzymes", "Pumping blood through the body"], correctIndex: 2,
            explanation: "Stomach muscle churns food while secretions support digestion. Mixed contents then pass gradually into the small intestine.", part: .stomach
        ),
        AnatomyQuestion(
            id: "small-intestine-absorption", prompt: "Where are most digested nutrients absorbed?",
            options: ["Stomach", "Large intestine", "Esophagus", "Small intestine"], correctIndex: 3,
            explanation: "The small intestine provides extensive absorptive surface. Nutrients enter blood or lymph through its lining.", part: .smallIntestine
        ),
        AnatomyQuestion(
            id: "large-intestine-name", prompt: "Why is the large intestine called “large”?",
            options: ["Its diameter is wider than the small intestine's.", "It is longer than the small intestine.", "It contains all the body's digestive organs.", "It absorbs all nutrients from food."], correctIndex: 0,
            explanation: "The name describes width. The large intestine is shorter, and its jobs include recovering water and forming feces.", part: .largeIntestine
        ),
        AnatomyQuestion(
            id: "left-kidney-nephron", prompt: "What is a nephron?",
            options: ["The tube linking a kidney to the bladder", "A microscopic kidney unit that helps form urine", "The tube carrying urine out of the body", "The outer protective capsule of a kidney"], correctIndex: 1,
            explanation: "A nephron filters fluid from blood plasma and modifies that fluid through reabsorption and secretion.", part: .leftKidney
        ),
        AnatomyQuestion(
            id: "right-kidney-position", prompt: "Why does the right kidney usually sit a little lower than the left?",
            options: ["The right lung has one lobe.", "The bladder is in the chest.", "The liver occupies space above it.", "Urine only flows on the right side."], correctIndex: 2,
            explanation: "The liver's position helps account for the right kidney's lower level. Both kidneys lie toward the back of the abdomen.", part: .rightKidney
        ),
        AnatomyQuestion(
            id: "bladder-route", prompt: "Which route correctly follows urine leaving a kidney?",
            options: ["Kidney → trachea → bladder", "Kidney → bladder → ureter", "Kidney → urethra → bladder", "Kidney → ureter → bladder → urethra"], correctIndex: 3,
            explanation: "A ureter delivers urine to the bladder for storage. The urethra is the exit route from the bladder.", part: .bladder
        ),
        AnatomyQuestion(
            id: "patient-left", prompt: "You face the model from the front. Where is the person's left lung relative to you?",
            options: ["On your right", "On your left", "Its name changes when the model turns", "Both lungs count as left"], correctIndex: 0,
            explanation: "Anatomical left and right belong to the person being described. Rotating the model never changes an organ's name.", part: .leftLung
        ),
        AnatomyQuestion(
            id: "heart-body-circuit", prompt: "Which chamber sends blood into the aorta toward the body?",
            options: ["Right atrium", "Left ventricle", "Left atrium", "Right ventricle"], correctIndex: 1,
            explanation: "The left ventricle pumps into the aorta. The right ventricle supplies the separate pulmonary route to the lungs.", part: .heart
        ),
        AnatomyQuestion(
            id: "intestine-surface-area", prompt: "How do villi and microvilli help the small intestine do its job?",
            options: ["They pump air into the lungs.", "They make the intestine a blood filter.", "They increase surface area for absorption.", "They turn the intestine into a storage bladder."], correctIndex: 2,
            explanation: "These small projections increase contact between intestinal contents and absorptive tissue.", part: .smallIntestine
        )
    ]

    private static func source(_ id: String, _ section: String, _ page: String) -> AnatomySource {
        // The path segments are fixed, reviewed publisher URLs, not runtime input.
        AnatomySource(id: id, title: "OpenStax Anatomy & Physiology 2e · \(section)",
                      url: URL(string: "https://openstax.org/books/anatomy-and-physiology-2e/pages/\(page)")!)
    }
}
