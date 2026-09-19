const {onCall, HttpsError} = require("firebase-functions/v2/https");
const {onInit} = require("firebase-functions/v2/core");
const admin = require("firebase-admin");

let db;

onInit(() => {
  admin.initializeApp();
  db = admin.firestore();
});

let openaiClient = null;
const OPENAI_TIMEOUT_MS = 120000;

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
      maxRetries: 2,
      timeout: OPENAI_TIMEOUT_MS,
    });
  }
  return openaiClient;
}

const DEFAULT_TOKEN_BUDGET = 100000;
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

/**
 * Converts chat-style roles to Responses API roles.
 * @param {string} role The incoming role.
 * @return {string} The normalized role.
 */
function normalizeResponseRole(role) {
  if (role === "assistant" || role === "system") {
    return role;
  }
  return "user";
}

/**
 * Converts incoming message content into Responses API content parts.
 * @param {*} content The incoming content value.
 * @return {Array<Object>} Normalized content parts.
 */
function buildResponseInputContent(content) {
  if (typeof content === "string") {
    return content.trim() ? [{type: "input_text", text: content}] : [];
  }

  if (!Array.isArray(content)) {
    return [];
  }

  return content.map((item) => {
    if (!item || typeof item !== "object") {
      return null;
    }

    if (
      (item.type === "text" ||
        item.type === "input_text" ||
        item.type === "output_text") &&
      typeof item.text === "string"
    ) {
      return {type: "input_text", text: item.text};
    }

    if (
      item.type === "image_url" &&
      item.image_url &&
      typeof item.image_url === "object" &&
      typeof item.image_url.url === "string"
    ) {
      const imagePart = {
        type: "input_image",
        image_url: item.image_url.url,
      };

      if (typeof item.image_url.detail === "string") {
        imagePart.detail = item.image_url.detail;
      }

      return imagePart;
    }

    if (item.type === "input_image" && typeof item.image_url === "string") {
      const imagePart = {
        type: "input_image",
        image_url: item.image_url,
      };

      if (typeof item.detail === "string") {
        imagePart.detail = item.detail;
      }

      return imagePart;
    }

    return null;
  }).filter(Boolean);
}

/**
 * Converts chat-style messages into Responses API input messages.
 * @param {Array<Object>} messages The incoming messages.
 * @return {Array<Object>} Normalized response input.
 */
function buildResponseInputMessages(messages) {
  if (!Array.isArray(messages)) {
    return [];
  }

  return messages.map((message) => ({
    role: normalizeResponseRole(message.role),
    content: buildResponseInputContent(message.content),
  })).filter((message) => message.content.length > 0);
}

/**
 * Extracts text from a Responses API content item.
 * @param {Object} contentItem The content item.
 * @return {string} The extracted text.
 */
function extractResponseContentText(contentItem) {
  if (typeof contentItem?.text === "string") {
    return contentItem.text;
  }

  if (
    contentItem &&
    contentItem.text &&
    typeof contentItem.text === "object" &&
    typeof contentItem.text.value === "string"
  ) {
    return contentItem.text.value;
  }

  return "";
}

/**
 * Extracts assistant text from a Responses API payload.
 * @param {Object} response The OpenAI response.
 * @return {string} The assistant output text.
 */
function extractTextFromResponse(response) {
  if (typeof response.output_text === "string" && response.output_text.trim()) {
    return response.output_text.trim();
  }

  if (!Array.isArray(response.output)) {
    return "";
  }

  const parts = [];

  for (const item of response.output) {
    if (!item || item.type !== "message" || !Array.isArray(item.content)) {
      continue;
    }

    for (const contentItem of item.content) {
      const text = extractResponseContentText(contentItem);
      if (
        (contentItem.type === "output_text" || contentItem.type === "text") &&
        text
      ) {
        parts.push(text);
      }
    }
  }

  return parts.join("\n").trim();
}

/**
 * Builds a structured details object for incomplete Responses API output.
 * @param {string} operation The calling function name.
 * @param {Object} response The provider response.
 * @return {Object} Serializable error details.
 */
function buildIncompleteResponseDetails(operation, response) {
  return {
    provider: "openai",
    operation,
    status: typeof response?.status === "string" ? response.status : null,
    reason: typeof response?.incomplete_details?.reason === "string" ?
      response.incomplete_details.reason :
      null,
    responseId: typeof response?.id === "string" ? response.id : null,
    usage: response?.usage || null,
  };
}

/**
 * Extracts total token usage from a Responses API payload.
 * @param {Object} response The OpenAI response.
 * @return {number} Total consumed tokens.
 */
function extractTokenUsage(response) {
  if (
    response &&
    response.usage &&
    typeof response.usage.total_tokens === "number"
  ) {
    return response.usage.total_tokens;
  }

  const inputTokens = response &&
    response.usage &&
    typeof response.usage.input_tokens === "number" ?
      response.usage.input_tokens : 0;
  const outputTokens = response &&
    response.usage &&
    typeof response.usage.output_tokens === "number" ?
      response.usage.output_tokens : 0;

  return inputTokens + outputTokens;
}

/**
 * Redacts secrets from provider error messages.
 * @param {*} message The incoming message.
 * @return {string} A sanitized error string.
 */
function sanitizeErrorMessage(message) {
  if (typeof message !== "string" || !message.trim()) {
    return "Unknown error.";
  }

  return message.replace(/sk-[A-Za-z0-9_-]+/g, "[redacted]");
}

/**
 * Creates a structured error payload for Firebase callables.
 * @param {string} operation The operation name.
 * @param {*} error The raw error object.
 * @return {Object} Serializable error details.
 */
function buildOpenAIErrorDetails(operation, error) {
  return {
    provider: "openai",
    operation,
    name: typeof error?.name === "string" ? error.name : null,
    message: sanitizeErrorMessage(error?.message),
    status: typeof error?.status === "number" ? error.status : null,
    code: typeof error?.code === "string" ? error.code : null,
    type: typeof error?.type === "string" ? error.type : null,
    requestId: typeof error?.requestID === "string" ?
      error.requestID :
      (typeof error?.request_id === "string" ? error.request_id : null),
  };
}

/**
 * Logs a structured provider failure.
 * @param {string} operation The operation name.
 * @param {*} error The raw error object.
 * @return {Object} The serialized error details.
 */
function logOpenAIError(operation, error) {
  const details = buildOpenAIErrorDetails(operation, error);
  console.error(`${operation} error:`, JSON.stringify(details));

  if (typeof error?.cause?.message === "string") {
    console.error(
        `${operation} cause:`,
        sanitizeErrorMessage(error.cause.message),
    );
  }

  if (error?.error && typeof error.error === "object") {
    console.error(
        `${operation} provider payload:`,
        JSON.stringify(error.error),
    );
  }

  return details;
}

/**
 * Converts provider failures into user-facing Firebase errors.
 * @param {string} operation The operation name.
 * @param {*} error The raw error object.
 * @return {HttpsError} The Firebase callable error.
 */
function toAIHttpsError(operation, error) {
  if (error instanceof HttpsError) {
    return error;
  }

  const details = logOpenAIError(operation, error);
  const message = details.message || "Unknown error.";
  let code = "internal";
  let publicMessage = `AI request failed: ${message}`;

  if (details.status === 400) {
    code = "invalid-argument";
    publicMessage = `The AI request was rejected: ${message}`;
  } else if (details.status === 401 || details.status === 403) {
    code = "failed-precondition";
    publicMessage =
      "The AI service API key is invalid or missing permissions.";
  } else if (details.status === 404) {
    code = "not-found";
    publicMessage = `The requested AI model was not found: ${message}`;
  } else if (
    details.status === 408 ||
    details.code === "ETIMEDOUT" ||
    details.code === "ECONNRESET" ||
    /timed? out/i.test(message)
  ) {
    code = "deadline-exceeded";
    publicMessage = "The AI service timed out. Please try again.";
  } else if (details.status === 429) {
    code = "resource-exhausted";
    publicMessage =
      "The AI service is rate-limited right now. Please try again soon.";
  } else if (details.status && details.status >= 500) {
    code = "unavailable";
    publicMessage = "The AI service is temporarily unavailable.";
  } else if (
    /connection error|network|fetch failed|socket hang up/i.test(message) ||
    details.code === "ECONNREFUSED" ||
    details.code === "ENOTFOUND"
  ) {
    code = "unavailable";
    publicMessage =
      "The server could not reach the AI service. Please try again.";
  }

  return new HttpsError(code, publicMessage, details);
}

/**
 * Creates a stable assistant payload for the iOS client.
 * @param {string} text The assistant message.
 * @param {number} tokensConsumed The total tokens consumed.
 * @param {string|null} responseId The provider response id.
 * @return {Object} Serializable callable payload.
 */
function makeAssistantPayload(text, tokensConsumed, responseId = null) {
  return {
    info: {
      role: "assistant",
      content: text,
    },
    content: text,
    max_tokens: tokensConsumed,
    responseId,
  };
}

/**
 * Executes a text response request against the OpenAI Responses API.
 * @param {Object} options Request options.
 * @param {string} options.operation The calling function name.
 * @param {string} options.model The model name.
 * @param {Array<Object>} options.messages The input messages.
 * @param {number} options.maxOutputTokens The output token cap.
 * @param {string=} options.instructions Optional system instructions.
 * @return {Promise<Object>} The text, tokens, and response id.
 */
async function requestAIText({
  operation,
  model,
  messages,
  maxOutputTokens,
  instructions,
  textFormat,
  reasoning,
}) {
  const client = getOpenAIClient();
  const input = buildResponseInputMessages(messages);

  if (input.length === 0) {
    throw new HttpsError(
        "invalid-argument",
        "The AI request had no valid message content.",
    );
  }

  const request = {
    model,
    input,
    max_output_tokens: maxOutputTokens,
  };

  if (typeof instructions === "string" && instructions.trim()) {
    request.instructions = instructions;
  }

  if (textFormat && typeof textFormat === "object") {
    request.text = {format: textFormat};
  }

  if (reasoning && typeof reasoning === "object") {
    request.reasoning = reasoning;
  }

  try {
    const response = await client.responses.create(request);
    if (response?.status === "incomplete") {
      const details = buildIncompleteResponseDetails(operation, response);
      console.error(`${operation} incomplete response:`, JSON.stringify(details));

      if (details.reason === "max_output_tokens") {
        throw new HttpsError(
            "resource-exhausted",
            "The AI response hit the output token limit before it finished.",
            details,
        );
      }

      throw new HttpsError(
          "unavailable",
          "The AI response was incomplete. Please try again.",
          details,
      );
    }

    const text = extractTextFromResponse(response);

    if (!text) {
      const details = buildIncompleteResponseDetails(operation, response);
      console.error(`${operation} empty response:`, JSON.stringify(details));
      throw new HttpsError(
          "internal",
          "The AI service returned an empty response.",
          details,
      );
    }

    return {
      text,
      tokensConsumed: extractTokenUsage(response),
      responseId: typeof response.id === "string" ? response.id : null,
    };
  } catch (error) {
    throw toAIHttpsError(operation, error);
  }
}

/**
 * Checks whether the user has enough tokens remaining.
 * @param {string} uid The user's Firebase UID.
 * @param {number} requestedTokens The number of tokens requested.
 */
async function checkTokenBudget(uid, requestedTokens) {
  const userRef = db.collection("users").doc(uid);
  const userDoc = await userRef.get();

  if (userDoc.exists) {
    const userData = userDoc.data();
    const tokensUsed = userData.tokensUsed || 0;
    const tokenBudget = userData.tokenBudget || DEFAULT_TOKEN_BUDGET;

    if (tokensUsed + requestedTokens > tokenBudget) {
      throw new HttpsError(
          "resource-exhausted",
          "You have exceeded your token budget. " +
          `Used: ${tokensUsed}, Budget: ${tokenBudget}.`,
      );
    }
  }
}

/**
 * Records actual token usage after a successful OpenAI call.
 * @param {string} uid The user's Firebase UID.
 * @param {number} tokensConsumed The number of tokens consumed.
 */
async function recordTokenUsage(uid, tokensConsumed) {
  const userRef = db.collection("users").doc(uid);
  await userRef.set(
      {
        tokensUsed: admin.firestore.FieldValue.increment(tokensConsumed),
        lastRequest: admin.firestore.FieldValue.serverTimestamp(),
      },
      {merge: true},
  );
}

/**
 * Validates incoming request data.
 * @param {Object} data The request data object.
 * @param {Array<string>} requiredFields List of required field names.
 */
function validateRequestData(data, requiredFields) {
  if (!data || typeof data !== "object") {
    throw new HttpsError(
        "invalid-argument",
        "Request data must be a non-null object.",
    );
  }

  for (const field of requiredFields) {
    if (data[field] === undefined || data[field] === null) {
      throw new HttpsError(
          "invalid-argument",
          `Missing required field: "${field}".`,
      );
    }
  }

  if (data.message !== undefined && typeof data.message !== "string") {
    throw new HttpsError(
        "invalid-argument",
        "\"message\" must be a string.",
    );
  }
  if (data.model !== undefined && typeof data.model !== "string") {
    throw new HttpsError(
        "invalid-argument",
        "\"model\" must be a string.",
    );
  }
  if (data.max_tokens !== undefined && typeof data.max_tokens !== "number") {
    throw new HttpsError(
        "invalid-argument",
        "\"max_tokens\" must be a number.",
    );
  }
  if (data.system !== undefined && typeof data.system !== "string") {
    throw new HttpsError(
        "invalid-argument",
        "\"system\" must be a string.",
    );
  }
  if (data.imageData !== undefined && typeof data.imageData !== "string") {
    throw new HttpsError(
        "invalid-argument",
        "\"imageData\" must be a base64 string.",
    );
  }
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
      await checkTokenBudget(uid, data.max_tokens);

      const messages = [
        {role: "user", content: data.message},
      ];

      try {
        const completion = await requestAIText({
          operation: "getData",
          model: data.model,
          instructions: data.system,
          messages,
          maxOutputTokens: data.max_tokens,
        });
        const tokensConsumed = completion.tokensConsumed;

        recordTokenUsage(uid, tokensConsumed).catch((err) => {
          console.error("Failed to record token usage:", err);
        });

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
      const maxTokens = data.max_tokens || 2000;
      await checkTokenBudget(uid, maxTokens);

      try {
        const completion = await requestAIText({
          operation: "getMessages",
          model: data.model || "gpt-5",
          messages: data.messages,
          maxOutputTokens: maxTokens,
        });
        const tokensConsumed = completion.tokensConsumed;

        recordTokenUsage(uid, tokensConsumed).catch((err) => {
          console.error("Failed to record token usage:", err);
        });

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
      await checkTokenBudget(uid, data.max_tokens);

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
          operation: "getDataWithImage",
          model: data.model,
          instructions: data.system,
          messages,
          maxOutputTokens: data.max_tokens,
        });
        const tokensConsumed = completion.tokensConsumed;

        recordTokenUsage(uid, tokensConsumed).catch((err) => {
          console.error("Failed to record token usage:", err);
        });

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
      await checkTokenBudget(uid, data.max_tokens);

      const systemMessage =
        "Fix the grammar and spelling errors in the " +
        "following paragraph, sentence, or essay.";

      const messages = [
        {role: "user", content: data.message},
      ];

      try {
        const completion = await requestAIText({
          operation: "getDataGrammar",
          model: data.model || "gpt-5-mini",
          instructions: systemMessage,
          messages,
          maxOutputTokens: data.max_tokens,
        });
        const tokensConsumed = completion.tokensConsumed;

        recordTokenUsage(uid, tokensConsumed).catch((err) => {
          console.error("Failed to record token usage:", err);
        });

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

      const {deckId} = request.data;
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
      const cards = (deckData.cards || []).map((card) => ({
        term: card.term || "",
        definition: card.definition || "",
      }));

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

      const {shareId} = request.data;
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
      const cards = (shareData.cards || []).map((card) => ({
        term: card.term || "",
        definition: card.definition || "",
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
      await deckRef.set({
        topic: shareData.topic || "",
        field: shareData.field || "",
        subject: shareData.subject || "",
        date: admin.firestore.FieldValue.serverTimestamp(),
        dateString: fmt,
        cards: cards,
      });

      await db.collection("sharedDecks").doc(shareId).update({
        importCount: admin.firestore.FieldValue.increment(1),
      });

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
      if (!data.subject || !data.topics || !data.examDate) {
        throw new HttpsError(
            "invalid-argument",
            "subject, topics, and examDate are required.",
        );
      }

      const uid = request.auth.uid;
      const examDate = new Date(data.examDate);
      const today = new Date();
      const daysUntilExam = Math.max(
          1,
          Math.ceil((examDate - today) / (1000 * 60 * 60 * 24)),
      );
      const dailyMinutes = data.dailyStudyMinutes || 60;
      const topics = Array.isArray(data.topics) ?
          data.topics : [data.topics];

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
          operation: "generateStudyPlan",
          model: data.model || "gpt-5-mini",
          instructions: systemPrompt,
          messages: [
            {role: "user", content: userPrompt},
          ],
          maxOutputTokens: studyPlanMaxOutputTokens,
          textFormat: STUDY_PLAN_TEXT_FORMAT,
          reasoning: {effort: "minimal"},
        });
        const reply = completion.text;
        const tokensConsumed = completion.tokensConsumed;

        recordTokenUsage(uid, tokensConsumed).catch((err) => {
          console.error("Failed to record token usage:", err);
        });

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
                parseError: e instanceof Error ? e.message : String(e),
              },
          );
        }

        const dailyPlan = Array.isArray(parsedPlan) ?
          parsedPlan :
          parsedPlan?.dailyPlan;

        if (!Array.isArray(dailyPlan)) {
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

      const {deckId} = request.data;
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
      const cards = (deckData.cards || []).map((card) => ({
        term: card.term || "",
        definition: card.definition || "",
      }));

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
      await publicRef.set({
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
      await db.collection("users").doc(uid)
          .collection("flashcardDecks").doc(deckId)
          .update({publishedId: publicRef.id});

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

      const {publicDeckId} = request.data;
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

      // Remove publishedId from original deck
      const sourceDeckId = publicDoc.data().sourceDeckId;
      if (sourceDeckId) {
        await db.collection("users").doc(uid)
            .collection("flashcardDecks").doc(sourceDeckId)
            .update({publishedId: admin.firestore.FieldValue.delete()});
      }

      await db.collection("publicDecks").doc(publicDeckId).delete();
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

      const {publicDeckId} = request.data;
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

      const cards = (publicData.cards || []).map((card) => ({
        term: card.term || "",
        definition: card.definition || "",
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
      await deckRef.set({
        topic: publicData.topic || "",
        field: publicData.field || "",
        subject: publicData.subject || "",
        date: admin.firestore.FieldValue.serverTimestamp(),
        dateString: fmt,
        cards: cards,
      });

      // Increment import count on the public deck
      await db.collection("publicDecks").doc(publicDeckId).update({
        importCount: admin.firestore.FieldValue.increment(1),
      });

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

module.exports.__testing = {
  normalizeResponseRole,
  buildResponseInputContent,
  buildResponseInputMessages,
  extractResponseContentText,
  extractTextFromResponse,
  buildIncompleteResponseDetails,
  extractTokenUsage,
  sanitizeErrorMessage,
  buildOpenAIErrorDetails,
  toAIHttpsError,
  makeAssistantPayload,
  validateRequestData,
};
