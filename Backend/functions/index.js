const {onCall, HttpsError} = require("firebase-functions/v2/https");
const {onInit} = require("firebase-functions/v2/core");
const admin = require("firebase-admin");

let db;

onInit(() => {
  admin.initializeApp();
  db = admin.firestore();
});

let openaiClient = null;
const OPENAI_TIMEOUT_MS = 90000;

/**
 * Returns a singleton OpenAI client instance (lazy-loads the SDK).
 * @return {Object} The OpenAI client.
 */
function getOpenAIClient() {
  if (!openaiClient) {
    const apiKey = process.env.OPENAI_API_KEY;
    if (!apiKey) {
      throw new HttpsError(
          "failed-precondition",
          "OpenAI API key is not configured.",
      );
    }
    const OpenAI = require("openai");
    openaiClient = new OpenAI({
      apiKey,
      maxRetries: 0,
      timeout: OPENAI_TIMEOUT_MS,
    });
  }
  return openaiClient;
}

const STUDY_PLAN_TEXT_FORMAT = {
  type: "json_schema",
  name: "study_plan",
  strict: true,
  schema: {
    type: "object",
    additionalProperties: false,
    required: ["dailyPlan"],
    properties: {
      dailyPlan: {
        type: "array",
        items: {
          type: "object",
          additionalProperties: false,
          required: ["dayNumber", "date", "sessions"],
          properties: {
            dayNumber: {type: "integer"},
            date: {type: "string"},
            sessions: {
              type: "array",
              maxItems: 2,
              items: {
                type: "object",
                additionalProperties: false,
                required: ["type", "topic", "duration", "description"],
                properties: {
                  type: {
                    type: "string",
                    enum: [
                      "flashcard_review",
                      "mc_practice",
                      "concept_review",
                      "practice_problems",
                    ],
                  },
                  topic: {type: "string", maxLength: 80},
                  duration: {type: "integer"},
                  description: {type: "string", maxLength: 60},
                },
              },
            },
          },
        },
      },
    },
  },
};

const PUBLIC_LIBRARY_STARTER_DECKS = [
  {
    topic: "Cell Biology Launch Pack",
    field: "Biology",
    subject: "Science",
    cards: [
      {term: "Cell membrane", definition: "Controls what enters and leaves the cell."},
      {term: "Mitochondria", definition: "Produce ATP through cellular respiration."},
      {term: "Ribosome", definition: "Builds proteins from RNA instructions."},
      {term: "Diffusion", definition: "Movement from high to low concentration."},
      {term: "Active transport", definition: "Moves materials using energy."},
      {term: "Homeostasis", definition: "Keeping internal conditions stable."},
    ],
  },
  {
    topic: "Photosynthesis Essentials",
    field: "Biology",
    subject: "Science",
    cards: [
      {term: "Chloroplast", definition: "Organelle where photosynthesis happens."},
      {term: "Calvin cycle", definition: "Uses ATP and NADPH to fix carbon."},
      {term: "Stomata", definition: "Leaf pores that manage gas exchange."},
      {term: "Chlorophyll", definition: "Pigment that absorbs light energy."},
      {term: "Glucose", definition: "Sugar produced from photosynthesis."},
      {term: "Oxygen", definition: "Released as a byproduct of water splitting."},
    ],
  },
  {
    topic: "Genetics Quick Check",
    field: "Biology",
    subject: "Science",
    cards: [
      {term: "Gene", definition: "A DNA segment that codes for a trait."},
      {term: "Allele", definition: "A version of the same gene."},
      {term: "Genotype", definition: "The allele combination an organism has."},
      {term: "Phenotype", definition: "The observable expression of a trait."},
      {term: "Dominant", definition: "Trait expressed with one matching allele."},
      {term: "Recessive", definition: "Trait expressed only with two matching alleles."},
    ],
  },
  {
    topic: "Human Body Systems",
    field: "Life Science",
    subject: "Science",
    cards: [
      {term: "Circulatory system", definition: "Moves blood, oxygen, and nutrients."},
      {term: "Respiratory system", definition: "Handles gas exchange with the environment."},
      {term: "Digestive system", definition: "Breaks food down and absorbs nutrients."},
      {term: "Nervous system", definition: "Sends signals through the body."},
      {term: "Endocrine system", definition: "Uses hormones for long-term control."},
      {term: "Homeostasis", definition: "Maintaining balanced internal conditions."},
    ],
  },
  {
    topic: "Chemistry Bonding Basics",
    field: "Chemistry",
    subject: "Science",
    cards: [
      {term: "Ionic bond", definition: "Bond formed by electron transfer."},
      {term: "Covalent bond", definition: "Bond formed by sharing electrons."},
      {term: "Valence electrons", definition: "Outer-shell electrons used in bonding."},
      {term: "Electronegativity", definition: "An atom's pull on shared electrons."},
      {term: "Polar molecule", definition: "Molecule with uneven charge distribution."},
      {term: "Hydrogen bond", definition: "Weak attraction between polar molecules."},
    ],
  },
  {
    topic: "Quadratic Rescue Pack",
    field: "Algebra",
    subject: "Math",
    cards: [
      {term: "Vertex form", definition: "y = a(x - h)^2 + k"},
      {term: "Factoring", definition: "Rewrite a quadratic as multiplied binomials."},
      {term: "Discriminant", definition: "b^2 - 4ac tells how many real roots exist."},
      {term: "Axis of symmetry", definition: "x = -b / 2a"},
      {term: "Quadratic formula", definition: "x = (-b +/- sqrt(b^2 - 4ac)) / 2a"},
      {term: "Zeros", definition: "The x-values where the graph crosses the x-axis."},
    ],
  },
  {
    topic: "Geometry Angle Toolkit",
    field: "Geometry",
    subject: "Math",
    cards: [
      {term: "Acute angle", definition: "An angle less than 90 degrees."},
      {term: "Obtuse angle", definition: "An angle greater than 90 degrees."},
      {term: "Vertical angles", definition: "Opposite angles formed by intersecting lines."},
      {term: "Complementary angles", definition: "Two angles that add to 90 degrees."},
      {term: "Supplementary angles", definition: "Two angles that add to 180 degrees."},
      {term: "Triangle sum theorem", definition: "Interior angles of a triangle total 180 degrees."},
    ],
  },
  {
    topic: "Probability Starter Pack",
    field: "Probability",
    subject: "Math",
    cards: [
      {term: "Probability", definition: "A number that measures likelihood."},
      {term: "Sample space", definition: "The full set of possible outcomes."},
      {term: "Independent events", definition: "One outcome does not affect the other."},
      {term: "Mutually exclusive", definition: "Events that cannot happen together."},
      {term: "Experimental probability", definition: "Probability based on actual trials."},
      {term: "Theoretical probability", definition: "Probability based on known outcomes."},
    ],
  },
  {
    topic: "Derivatives Primer",
    field: "Calculus",
    subject: "Math",
    cards: [
      {term: "Derivative", definition: "Instantaneous rate of change."},
      {term: "Tangent line", definition: "Line that touches a curve at one point."},
      {term: "Power rule", definition: "Derivative of x^n is nx^(n-1)."},
      {term: "Product rule", definition: "Derivative of uv is u'v + uv'."},
      {term: "Chain rule", definition: "Differentiate the outer function times the inner derivative."},
      {term: "Critical point", definition: "Where the derivative is zero or undefined."},
    ],
  },
  {
    topic: "Statistics Core Terms",
    field: "Statistics",
    subject: "Math",
    cards: [
      {term: "Mean", definition: "Average of a data set."},
      {term: "Median", definition: "Middle value in ordered data."},
      {term: "Mode", definition: "Most frequent value in a data set."},
      {term: "Range", definition: "Difference between largest and smallest values."},
      {term: "Standard deviation", definition: "Measure of how spread out data is."},
      {term: "Outlier", definition: "A value far from the rest of the data."},
    ],
  },
  {
    topic: "Thesis and Evidence Builder",
    field: "Writing",
    subject: "English",
    cards: [
      {term: "Thesis statement", definition: "A clear claim that guides the whole response."},
      {term: "Topic sentence", definition: "The sentence that leads a paragraph."},
      {term: "Evidence", definition: "A quote, fact, or example that supports the claim."},
      {term: "Analysis", definition: "Explains why the evidence matters."},
      {term: "Transition", definition: "Connects one idea or paragraph to the next."},
      {term: "Counterclaim", definition: "A reasonable opposing view that you address."},
    ],
  },
  {
    topic: "Literary Devices Grab Bag",
    field: "Literature",
    subject: "English",
    cards: [
      {term: "Metaphor", definition: "A comparison that says one thing is another."},
      {term: "Simile", definition: "A comparison using like or as."},
      {term: "Foreshadowing", definition: "Hints about what will happen later."},
      {term: "Irony", definition: "A contrast between expectation and reality."},
      {term: "Imagery", definition: "Language that appeals to the senses."},
      {term: "Symbol", definition: "An object that stands for a larger idea."},
    ],
  },
  {
    topic: "Grammar Tune-Up",
    field: "Grammar",
    subject: "English",
    cards: [
      {term: "Comma splice", definition: "Two full sentences joined with only a comma."},
      {term: "Run-on sentence", definition: "Two full thoughts not properly separated."},
      {term: "Fragment", definition: "An incomplete sentence missing a full thought."},
      {term: "Subject-verb agreement", definition: "The subject and verb must match in number."},
      {term: "Pronoun antecedent", definition: "The noun a pronoun refers to."},
      {term: "Parallel structure", definition: "Use the same grammatical pattern in a series."},
    ],
  },
  {
    topic: "Poetry Analysis Basics",
    field: "Poetry",
    subject: "English",
    cards: [
      {term: "Speaker", definition: "The voice talking in the poem."},
      {term: "Tone", definition: "The speaker's attitude toward the subject."},
      {term: "Rhyme scheme", definition: "The pattern of end rhymes."},
      {term: "Enjambment", definition: "A line continues without a pause."},
      {term: "Stanza", definition: "A grouped set of poem lines."},
      {term: "Theme", definition: "The central idea or message."},
    ],
  },
  {
    topic: "US Government Core Facts",
    field: "Civics",
    subject: "Social Sciences",
    cards: [
      {term: "Legislative branch", definition: "Makes laws through Congress."},
      {term: "Executive branch", definition: "Carries out laws and is led by the president."},
      {term: "Judicial branch", definition: "Interprets laws through the courts."},
      {term: "Checks and balances", definition: "Each branch can limit the others."},
      {term: "Federalism", definition: "Power is shared between national and state governments."},
      {term: "Veto", definition: "The president rejects a bill."},
    ],
  },
  {
    topic: "World War II Landmarks",
    field: "World History",
    subject: "History",
    cards: [
      {term: "D-Day", definition: "Allied invasion of Normandy in 1944."},
      {term: "Pearl Harbor", definition: "Attack that brought the US into the war."},
      {term: "Battle of Stalingrad", definition: "Major Eastern Front turning point."},
      {term: "Yalta Conference", definition: "Meeting of Allied leaders near war's end."},
      {term: "VE Day", definition: "Victory in Europe Day."},
      {term: "VJ Day", definition: "Victory over Japan Day."},
    ],
  },
  {
    topic: "Supply and Demand",
    field: "Economics",
    subject: "Social Sciences",
    cards: [
      {term: "Demand", definition: "How much consumers want to buy."},
      {term: "Supply", definition: "How much producers are willing to sell."},
      {term: "Equilibrium", definition: "Where supply and demand meet."},
      {term: "Shortage", definition: "Demand is greater than supply."},
      {term: "Surplus", definition: "Supply is greater than demand."},
      {term: "Price ceiling", definition: "Legal maximum price."},
    ],
  },
  {
    topic: "Psychology Learning Theories",
    field: "Psychology",
    subject: "Social Sciences",
    cards: [
      {term: "Classical conditioning", definition: "Learning by association."},
      {term: "Operant conditioning", definition: "Learning through consequences."},
      {term: "Positive reinforcement", definition: "Adding a reward to increase behavior."},
      {term: "Negative reinforcement", definition: "Removing something unpleasant to increase behavior."},
      {term: "Punishment", definition: "A consequence that reduces behavior."},
      {term: "Observational learning", definition: "Learning by watching others."},
    ],
  },
  {
    topic: "Spanish Everyday Verbs",
    field: "Spanish I",
    subject: "Foreign Languages",
    cards: [
      {term: "ser", definition: "to be (essential traits)"},
      {term: "estar", definition: "to be (temporary state or location)"},
      {term: "tener", definition: "to have"},
      {term: "hacer", definition: "to do or make"},
      {term: "ir", definition: "to go"},
      {term: "querer", definition: "to want"},
    ],
  },
  {
    topic: "French Classroom Basics",
    field: "French I",
    subject: "Foreign Languages",
    cards: [
      {term: "bonjour", definition: "hello"},
      {term: "merci", definition: "thank you"},
      {term: "s'il vous plait", definition: "please"},
      {term: "je ne comprends pas", definition: "I do not understand"},
      {term: "le cahier", definition: "notebook"},
      {term: "la question", definition: "question"},
    ],
  },
];

// Shared with tests: validation/error handling must use the production implementation.
const aiHelpers = require("./lib/ai-helpers")(HttpsError);
const {makeAssistantPayload, validateRequestData, toAIHttpsError} = aiHelpers;
const aiService = require("./lib/ai-service")({getDB: () => db, getClient: getOpenAIClient, HttpsError, helpers: aiHelpers});
const requestAIText = (options) => aiService.complete(options);
const {validateDeckCards} = require("./lib/legacy-deck-validation")(HttpsError);
function validateDocumentID(data, field) {
  const value = data?.[field];
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) {
    throw new HttpsError("invalid-argument", `Provide a valid ${field}.`);
  }
  return value;
}

exports.getData = onCall(
    {timeoutSeconds: 300, memory: "1GiB", secrets: ["OPENAI_API_KEY"]},
    async (request) => {
      if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "You must be logged in to call this function.",
        );
      }

      const data = request.data;
      validateRequestData(data, ["message", "model", "max_tokens", "system"]);

      const uid = request.auth.uid;

      const messages = [
        {role: "user", content: data.message},
      ];

      try {
        const completion = await requestAIText({
          uid,
          operation: "getData",
          model: data.model,
          instructions: data.system,
          messages,
          maxOutputTokens: data.max_tokens,
        });
        const tokensConsumed = completion.tokensConsumed;

        return makeAssistantPayload(
            completion.text,
            tokensConsumed,
            completion.responseId,
        );
      } catch (error) {
        throw toAIHttpsError("getData", error);
      }
    },
);

exports.getMessages = onCall(
    {timeoutSeconds: 300, memory: "1GiB", secrets: ["OPENAI_API_KEY"]},
    async (request) => {
      if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "You must be logged in to call this function.",
        );
      }

      const data = request.data;
      if (!data || !Array.isArray(data.messages)) {
        throw new HttpsError(
            "invalid-argument",
            "\"messages\" must be an array of chat messages.",
        );
      }

      const uid = request.auth.uid;
      const maxTokens = data.max_tokens ?? 2000;

      try {
        const completion = await requestAIText({
          uid,
          operation: "getMessages",
          model: data.model ?? "gpt-4.1-mini",
          messages: data.messages,
          maxOutputTokens: maxTokens,
        });
        const tokensConsumed = completion.tokensConsumed;

        return makeAssistantPayload(
            completion.text,
            tokensConsumed,
            completion.responseId,
        );
      } catch (error) {
        throw toAIHttpsError("getMessages", error);
      }
    },
);

exports.getDataWithImage = onCall(
    {timeoutSeconds: 300, memory: "2GiB", secrets: ["OPENAI_API_KEY"]},
    async (request) => {
      if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "You must be logged in to call this function.",
        );
      }

      const data = request.data;
      validateRequestData(data, ["model", "max_tokens", "system"]);

      if (!data.imageData && !data.message) {
        throw new HttpsError(
            "invalid-argument",
            "Either \"imageData\" or \"message\" must be provided.",
        );
      }

      const uid = request.auth.uid;

      const userContent = [];
      if (data.message) {
        userContent.push({type: "text", text: data.message});
      }
      if (data.imageData) {
        userContent.push({
          type: "image_url",
          image_url: {
            url: "data:image/jpeg;base64," + data.imageData,
            detail: "high",
          },
        });
      }

      const messages = [
        {role: "user", content: userContent},
      ];

      try {
        const completion = await requestAIText({
          uid,
          operation: "getDataWithImage",
          model: data.model,
          instructions: data.system,
          messages,
          maxOutputTokens: data.max_tokens,
        });
        const tokensConsumed = completion.tokensConsumed;

        return makeAssistantPayload(
            completion.text,
            tokensConsumed,
            completion.responseId,
        );
      } catch (error) {
        throw toAIHttpsError("getDataWithImage", error);
      }
    },
);

exports.getDataGrammar = onCall(
    {timeoutSeconds: 300, memory: "1GiB", secrets: ["OPENAI_API_KEY"]},
    async (request) => {
      if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "You must be logged in to call this function.",
        );
      }

      const data = request.data;
      validateRequestData(data, ["message", "max_tokens"]);

      const uid = request.auth.uid;

      const systemMessage =
        "Fix the grammar and spelling errors in the " +
        "following paragraph, sentence, or essay.";

      const messages = [
        {role: "user", content: data.message},
      ];

      try {
        const completion = await requestAIText({
          uid,
          operation: "getDataGrammar",
          model: data.model ?? "gpt-5-mini",
          instructions: systemMessage,
          messages,
          maxOutputTokens: data.max_tokens,
        });
        const tokensConsumed = completion.tokensConsumed;

        return makeAssistantPayload(
            completion.text,
            tokensConsumed,
            completion.responseId,
        );
      } catch (error) {
        throw toAIHttpsError("getDataGrammar", error);
      }
    },
);

exports.shareDeck = onCall(
    {timeoutSeconds: 60, memory: "256MiB"},
    async (request) => {
      if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "You must be logged in to share a deck.",
        );
      }

      const deckId = validateDocumentID(request.data, "deckId");
      if (!deckId || typeof deckId !== "string") {
        throw new HttpsError(
            "invalid-argument",
            "\"deckId\" is required.",
        );
      }

      const uid = request.auth.uid;
      const deckDoc = await db.collection("users").doc(uid)
          .collection("flashcardDecks").doc(deckId).get();

      if (!deckDoc.exists) {
        throw new HttpsError("not-found", "Deck not found.");
      }

      const deckData = deckDoc.data();
      const cards = validateDeckCards(deckData);

      const shareRef = db.collection("sharedDecks").doc();
      const expiresAt = new Date();
      expiresAt.setDate(expiresAt.getDate() + 30);

      await shareRef.set({
        ownerId: uid,
        topic: deckData.topic || "",
        field: deckData.field || "",
        subject: deckData.subject || "",
        cards: cards,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
        expiresAt: admin.firestore.Timestamp.fromDate(expiresAt),
        importCount: 0,
      });

      return {
        shareId: shareRef.id,
        shareUrl: `https://aicademy.us/share/${shareRef.id}`,
      };
    },
);

exports.importSharedDeck = onCall(
    {timeoutSeconds: 60, memory: "256MiB"},
    async (request) => {
      if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "You must be logged in to import a deck.",
        );
      }

      const shareId = validateDocumentID(request.data, "shareId");
      if (!shareId || typeof shareId !== "string") {
        throw new HttpsError(
            "invalid-argument",
            "\"shareId\" is required.",
        );
      }

      const shareDoc = await db.collection("sharedDecks").doc(shareId).get();
      if (!shareDoc.exists) {
        throw new HttpsError(
            "not-found",
            "Shared deck not found or has expired.",
        );
      }

      const shareData = shareDoc.data();

      if (shareData.expiresAt && shareData.expiresAt.toDate() < new Date()) {
        throw new HttpsError(
            "not-found",
            "This shared deck has expired.",
        );
      }

      const uid = request.auth.uid;
      const cards = validateDeckCards(shareData).map((card) => ({
        term: card.term,
        definition: card.definition,
        mastered: false,
        interval: 1,
        easeFactor: 2.5,
        repetitions: 0,
      }));

      const fmt = new Date().toLocaleDateString("en-US", {
        month: "2-digit",
        day: "2-digit",
        year: "numeric",
      });

      const deckRef = db.collection("users").doc(uid)
          .collection("flashcardDecks").doc();
      const batch = db.batch();
      batch.set(deckRef, {
        topic: shareData.topic || "",
        field: shareData.field || "",
        subject: shareData.subject || "",
        date: admin.firestore.FieldValue.serverTimestamp(),
        dateString: fmt,
        cards: cards,
      });

      batch.update(db.collection("sharedDecks").doc(shareId), {
        importCount: admin.firestore.FieldValue.increment(1),
      });
      await batch.commit();

      return {
        deckId: deckRef.id,
        topic: shareData.topic,
        cardCount: cards.length,
      };
    },
);

exports.generateStudyPlan = onCall(
    {timeoutSeconds: 300, memory: "1GiB", secrets: ["OPENAI_API_KEY"]},
    async (request) => {
      if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "You must be logged in.",
        );
      }

      const data = request.data;
      if (!data || typeof data !== "object" || !data.subject || !data.topics || !data.examDate) {
        throw new HttpsError(
            "invalid-argument",
            "subject, topics, and examDate are required.",
        );
      }
      validateRequestData(data, ["subject", "topics", "examDate"]);

      const uid = request.auth.uid;
      const examDate = new Date(data.examDate);
      const today = new Date();
      const daysUntilExam = Math.max(
          1,
          Math.ceil((examDate - today) / (1000 * 60 * 60 * 24)),
      );
      const dailyMinutes = data.dailyStudyMinutes ?? 60;
      const topics = Array.isArray(data.topics) ? data.topics : [data.topics];
      const boundedText = (value, max) => typeof value === "string" && value.trim().length > 0 && value.length <= max;
      if (!boundedText(data.subject, 80) || (data.field !== undefined && !boundedText(data.field, 80)) ||
          (data.title !== undefined && !boundedText(data.title, 120)) ||
          !Number.isFinite(examDate.getTime()) || examDate <= today || daysUntilExam > 30 ||
          !Number.isInteger(dailyMinutes) || dailyMinutes < 15 || dailyMinutes > 180 ||
          !topics.length || topics.length > 20 || !topics.every((topic) => boundedText(topic, 150))) {
        throw new HttpsError("invalid-argument", "Use 1–20 short topics, a test date in the next 30 days, and 15–180 daily minutes.");
      }

      const systemPrompt = `You are a study plan generator.
Build a study plan that uses spaced repetition, balances the topics across ${daysUntilExam} days,
keeps each day near ${dailyMinutes} minutes total, mixes activity types for variety,
and increases review intensity near the exam date.
Return the plan using the provided JSON schema.
Keep the plan compact.
Use no more than 2 sessions per day.
Keep each session description extremely short, like a 3-8 word action label.
Do not add any text outside the JSON schema.`;

      const userPrompt = `Create a ${daysUntilExam}-day study plan for ${data.subject}${data.field ? " (" + data.field + ")" : ""}.
Topics: ${topics.join(", ")}
Exam date: ${data.examDate}
Daily study time: ${dailyMinutes} minutes
Start date: ${today.toISOString().split("T")[0]}
Keep each day concise and practical.`;

      const studyPlanMaxOutputTokens = Math.min(
          8000,
          Math.max(2500, daysUntilExam * 180),
      );

      try {
        const completion = await requestAIText({
          uid,
          operation: "generateStudyPlan",
          model: data.model ?? "gpt-5-mini",
          instructions: systemPrompt,
          messages: [
            {role: "user", content: userPrompt},
          ],
          maxOutputTokens: studyPlanMaxOutputTokens,
          textFormat: STUDY_PLAN_TEXT_FORMAT,
          ...((data.model ?? "gpt-5-mini").startsWith("gpt-5") ? {reasoning: {effort: "minimal"}} : {}),
        });
        const reply = completion.text;
        const tokensConsumed = completion.tokensConsumed;

        let parsedPlan;
        try {
          parsedPlan = JSON.parse(reply);
        } catch (e) {
          throw new HttpsError(
              "internal",
              "The AI study plan response could not be parsed.",
              {
                provider: "openai",
                operation: "generateStudyPlan",
                responseId: completion.responseId,
              },
          );
        }

        const dailyPlan = Array.isArray(parsedPlan) ?
          parsedPlan :
          parsedPlan?.dailyPlan;

        if (!Array.isArray(dailyPlan) || dailyPlan.length !== daysUntilExam || dailyPlan.some((day, index) =>
          !day || day.dayNumber !== index + 1 || typeof day.date !== "string" ||
          !Array.isArray(day.sessions) || day.sessions.length < 1 || day.sessions.length > 2 ||
          day.sessions.some((session) => !session || !Number.isInteger(session.duration) || session.duration < 1 || session.duration > dailyMinutes ||
            !["flashcard_review", "mc_practice", "concept_review", "practice_problems"].includes(session.type) ||
            !boundedText(session.topic, 80) || !boundedText(session.description, 60)) ||
          day.sessions.reduce((sum, session) => sum + session.duration, 0) > dailyMinutes)) {
          throw new HttpsError(
              "internal",
              "The AI study plan response had an invalid format.",
              {
                provider: "openai",
                operation: "generateStudyPlan",
                responseId: completion.responseId,
              },
          );
        }

        const planRef = db.collection("users").doc(uid)
            .collection("studyPlans").doc();
        const planData = {
          title: data.title || `${data.subject} Study Plan`,
          examDate: admin.firestore.Timestamp.fromDate(examDate),
          subject: data.subject,
          field: data.field || "",
          topics: topics,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          status: "active",
          notificationsEnabled: false,
          dailyStudyTime: "",
          dailyPlan: dailyPlan,
        };

        await planRef.set(planData);

        return {
          planId: planRef.id,
          plan: planData,
          tokensUsed: tokensConsumed,
          responseId: completion.responseId,
        };
      } catch (error) {
        throw toAIHttpsError("generateStudyPlan", error);
      }
    },
);

exports.seedPublicLibraryIfEmpty = onCall(
    {timeoutSeconds: 60, memory: "256MiB"},
    async (request) => {
      if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "You must be logged in to seed the public library.",
        );
      }
      if (request.auth.token?.admin !== true) {
        throw new HttpsError("permission-denied", "Public starter material is managed by administrators.");
      }

      const markerRef = db.collection("appSeed").doc("publicLibrary");
      const starterDeckSnapshot = await db.collection("publicDecks")
          .where("isStarterSeed", "==", true)
          .get();

      const existingTopics = new Set(
          starterDeckSnapshot.docs.map((doc) => doc.data().topic).filter(Boolean),
      );
      const decksToCreate = PUBLIC_LIBRARY_STARTER_DECKS.filter(
          (deck) => !existingTopics.has(deck.topic),
      );

      if (decksToCreate.length > 0) {
        const batch = db.batch();

        decksToCreate.forEach((deck, index) => {
          const publicRef = db.collection("publicDecks").doc();
          batch.set(publicRef, {
            ownerId: "studyai-seed",
            ownerName: "Carlisle",
            sourceDeckId: `starter-seed-${existingTopics.size + index + 1}`,
            topic: deck.topic,
            field: deck.field,
            subject: deck.subject,
            cards: deck.cards,
            cardCount: deck.cards.length,
            publishedAt: admin.firestore.FieldValue.serverTimestamp(),
            importCount: 0,
            isStarterSeed: true,
          });
        });

        batch.set(markerRef, {
          seededAt: admin.firestore.FieldValue.serverTimestamp(),
          source: "carlisle-starter-library",
          deckCount: PUBLIC_LIBRARY_STARTER_DECKS.length,
        }, {merge: true});

        await batch.commit();
      }

      return {
        seeded: decksToCreate.length > 0,
        count: decksToCreate.length,
      };
    },
);

exports.publishDeck = onCall(
    {timeoutSeconds: 60, memory: "256MiB"},
    async (request) => {
      if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "You must be logged in to publish a deck.",
        );
      }

      const deckId = validateDocumentID(request.data, "deckId");
      if (!deckId || typeof deckId !== "string") {
        throw new HttpsError(
            "invalid-argument",
            "\"deckId\" is required.",
        );
      }

      const uid = request.auth.uid;
      const deckDoc = await db.collection("users").doc(uid)
          .collection("flashcardDecks").doc(deckId).get();

      if (!deckDoc.exists) {
        throw new HttpsError("not-found", "Deck not found.");
      }

      const deckData = deckDoc.data();
      const cards = validateDeckCards(deckData);

      if (cards.length === 0) {
        throw new HttpsError(
            "failed-precondition",
            "Cannot publish an empty deck.",
        );
      }

      // Get user display name
      const userDoc = await db.collection("users").doc(uid).get();
      const userData = userDoc.exists ? userDoc.data() : {};
      const ownerName = [userData.firstName, userData.lastName]
          .filter(Boolean).join(" ") || "Anonymous";

      const publicRef = db.collection("publicDecks").doc();
      const batch = db.batch();
      batch.set(publicRef, {
        ownerId: uid,
        ownerName: ownerName,
        sourceDeckId: deckId,
        topic: deckData.topic || "",
        field: deckData.field || "",
        subject: deckData.subject || "",
        cards: cards,
        cardCount: cards.length,
        publishedAt: admin.firestore.FieldValue.serverTimestamp(),
        importCount: 0,
      });

      // Mark the original deck as published
      batch.update(db.collection("users").doc(uid)
          .collection("flashcardDecks").doc(deckId), {publishedId: publicRef.id});
      await batch.commit();

      return {
        publicDeckId: publicRef.id,
        cardCount: cards.length,
      };
    },
);

exports.unpublishDeck = onCall(
    {timeoutSeconds: 60, memory: "256MiB"},
    async (request) => {
      if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "You must be logged in.",
        );
      }

      const publicDeckId = validateDocumentID(request.data, "publicDeckId");
      if (!publicDeckId || typeof publicDeckId !== "string") {
        throw new HttpsError(
            "invalid-argument",
            "\"publicDeckId\" is required.",
        );
      }

      const uid = request.auth.uid;
      const publicDoc = await db.collection("publicDecks")
          .doc(publicDeckId).get();

      if (!publicDoc.exists) {
        throw new HttpsError("not-found", "Public deck not found.");
      }

      if (publicDoc.data().ownerId !== uid) {
        throw new HttpsError(
            "permission-denied",
            "You can only unpublish your own decks.",
        );
      }

      // Missing/deleted source material must never prevent removing a public copy.
      await db.runTransaction(async (tx) => {
        const ref = db.collection("publicDecks").doc(publicDeckId);
        const current = await tx.get(ref);
        if (!current.exists) return;
        if (current.data().ownerId !== uid) throw new HttpsError("permission-denied", "You can only unpublish your own decks.");
        const sourceDeckId = current.data().sourceDeckId;
        const sourceRef = typeof sourceDeckId === "string" && /^[A-Za-z0-9_-]{1,128}$/.test(sourceDeckId) ?
          db.collection("users").doc(uid).collection("flashcardDecks").doc(sourceDeckId) : null;
        const source = sourceRef ? await tx.get(sourceRef) : null;
        if (source?.exists && source.data().publishedId === publicDeckId) tx.update(sourceRef, {publishedId: admin.firestore.FieldValue.delete()});
        tx.delete(ref);
      });
      return {success: true};
    },
);

exports.importPublicDeck = onCall(
    {timeoutSeconds: 60, memory: "256MiB"},
    async (request) => {
      if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "You must be logged in to import a deck.",
        );
      }

      const publicDeckId = validateDocumentID(request.data, "publicDeckId");
      if (!publicDeckId || typeof publicDeckId !== "string") {
        throw new HttpsError(
            "invalid-argument",
            "\"publicDeckId\" is required.",
        );
      }

      const publicDoc = await db.collection("publicDecks")
          .doc(publicDeckId).get();

      if (!publicDoc.exists) {
        throw new HttpsError("not-found", "Public deck not found.");
      }

      const publicData = publicDoc.data();
      const uid = request.auth.uid;

      const cards = validateDeckCards(publicData).map((card) => ({
        term: card.term,
        definition: card.definition,
        mastered: false,
        interval: 1,
        easeFactor: 2.5,
        repetitions: 0,
      }));

      const fmt = new Date().toLocaleDateString("en-US", {
        month: "2-digit",
        day: "2-digit",
        year: "numeric",
      });

      const deckRef = db.collection("users").doc(uid)
          .collection("flashcardDecks").doc();
      const batch = db.batch();
      batch.set(deckRef, {
        topic: publicData.topic || "",
        field: publicData.field || "",
        subject: publicData.subject || "",
        date: admin.firestore.FieldValue.serverTimestamp(),
        dateString: fmt,
        cards: cards,
      });

      // Increment import count on the public deck
      batch.update(db.collection("publicDecks").doc(publicDeckId), {
        importCount: admin.firestore.FieldValue.increment(1),
      });
      await batch.commit();

      return {
        deckId: deckRef.id,
        topic: publicData.topic,
        cardCount: cards.length,
      };
    },
);

// Shared AP libraries are separate from the legacy public-deck features.
// All access goes through authenticated callables and server-owned membership.
const sharedLibraries = require("./lib/shared-libraries")({getDB: () => db, HttpsError});
const sharedLibraryOptions = {
  region: "us-central1", timeoutSeconds: 30, memory: "256MiB", maxInstances: 10,
};
exports.sharedLibraryCreate = onCall(sharedLibraryOptions, sharedLibraries.create);
exports.sharedLibraryJoin = onCall(sharedLibraryOptions, sharedLibraries.join);
exports.sharedLibraryList = onCall(sharedLibraryOptions, sharedLibraries.list);
exports.sharedLibraryGet = onCall(sharedLibraryOptions, sharedLibraries.get);
exports.sharedLibrarySaveCard = onCall(sharedLibraryOptions, sharedLibraries.saveCard);
exports.sharedLibraryDeleteCard = onCall(sharedLibraryOptions, sharedLibraries.deleteCard);
exports.sharedLibraryLeave = onCall(sharedLibraryOptions, sharedLibraries.leave);
exports.sharedLibraryDelete = onCall(sharedLibraryOptions, sharedLibraries.deleteLibrary);
const sharedPacks = require("./lib/shared-packs")({getDB: () => db, HttpsError});
exports.sharedPackList = onCall(sharedLibraryOptions, sharedPacks.list);
exports.sharedPackGet = onCall(sharedLibraryOptions, sharedPacks.get);
exports.sharedPackSave = onCall(sharedLibraryOptions, sharedPacks.save);
exports.sharedPackDelete = onCall(sharedLibraryOptions, sharedPacks.remove);
exports.sharedPackReport = onCall(sharedLibraryOptions, sharedPacks.report);
exports.sharedPackResolve = onCall(sharedLibraryOptions, sharedPacks.resolve);

module.exports.__testing = aiHelpers;
