module.exports = function createAIHelpers(HttpsError) {
function normalizeResponseRole(role) {
  if (role === "assistant" || role === "system") {
    return role;
  }
  return "user";
}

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

function buildResponseInputMessages(messages) {
  if (!Array.isArray(messages)) {
    return [];
  }

  return messages.filter((message) => message && typeof message === "object").map((message) => {
    const role = normalizeResponseRole(message.role);
    const content = buildResponseInputContent(message.content);
    // The Responses API rejects input_text (and images) in assistant turns:
    // earlier replies must be output_text. Send them as plain text instead.
    if (role === "assistant") {
      const text = content.filter((part) => part.type === "input_text").map((part) => part.text).join("\n\n");
      return {role, content: text.trim() ? [{type: "output_text", text}] : []};
    }
    return {role, content};
  }).filter((message) => message.content.length > 0);
}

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

function sanitizeErrorMessage(message) {
  if (typeof message !== "string" || !message.trim()) {
    return "Unknown error.";
  }

  return message.replace(/sk-[A-Za-z0-9_-]+/g, "[redacted]");
}

function buildOpenAIErrorDetails(operation, error) {
  return {
    provider: "openai",
    operation,
    name: typeof error?.name === "string" ? error.name : null,
    // Provider messages can echo private prompts, images, or credentials.
    message: "The AI service request failed.",
    status: typeof error?.status === "number" ? error.status : null,
    code: typeof error?.code === "string" ? error.code : null,
    type: typeof error?.type === "string" ? error.type : null,
    // A parameter name (for example "reasoning.effort"), never a value.
    param: typeof error?.param === "string" && error.param.length <= 120 ? error.param : null,
    requestId: typeof error?.requestID === "string" ?
      error.requestID :
      (typeof error?.request_id === "string" ? error.request_id : null),
  };
}

function toAIHttpsError(operation, error) {
  if (error instanceof HttpsError) {
    return error;
  }

  const details = buildOpenAIErrorDetails(operation, error);
  const message = typeof error?.message === "string" ? error.message : "Unknown error.";
  let code = "internal";
  let publicMessage = "The AI request failed. Please try again.";

  if (details.status === 400) {
    code = "invalid-argument";
    publicMessage = "The AI request was rejected. Try a smaller request.";
  } else if (details.status === 401 || details.status === 403) {
    code = "failed-precondition";
    publicMessage =
      "The AI service API key is invalid or missing permissions.";
  } else if (details.status === 404) {
    code = "not-found";
    publicMessage = "The requested study model is unavailable.";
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

function validateRequestData(data, requiredFields) {
  if (!data || typeof data !== "object" || Array.isArray(data)) {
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

return {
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
};
