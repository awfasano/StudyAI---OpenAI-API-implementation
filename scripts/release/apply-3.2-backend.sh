#!/bin/zsh
# AIcademy 3.2 production backend fixes (Firebase project studyai-a9aaf).
#  1. Deploys the AI chat fix, failure-reason logging and the extended App Review
#     sandbox window to the five V2 AI functions plus the two billing readers.
#  2. Turns on the Firebase App Check API (it was never enabled, so every app
#     request carried an unusable App Check token).
#  3. Registers the iOS app's Apple team and App Attest so devices can get tokens.
# App Check enforcement stays OFF, so nothing is blocked by steps 2-3.
set -euo pipefail
cd "${0:A:h}/../../Backend"
export PATH="$HOME/.nvm/versions/node/v22.16.0/bin:$PATH"
PROJECT=studyai-a9aaf
PROJECT_NUMBER=664343539341
APP=1:664343539341:ios:7eab5287401007165d7cc4

echo "1/3 Deploying 7 functions (about 5 minutes)…"
firebase deploy --project "$PROJECT" --non-interactive --only \
  functions:getMessagesV2,functions:getDataV2,functions:getDataWithImageV2,functions:generateStudyPlanV2,functions:getDataGrammarV2,functions:getStudyAccess,functions:syncStudyBilling

echo "2/3 Enabling the Firebase App Check API…"
gcloud services enable firebaseappcheck.googleapis.com --project "$PROJECT"

echo "3/3 Registering Apple team P2HHS9CUR6 and App Attest for the iOS app…"
TOKEN=$(gcloud auth print-access-token)
H=(-H "Authorization: Bearer $TOKEN" -H "x-goog-user-project: $PROJECT" -H "Content-Type: application/json")
curl -sf -X PATCH "${H[@]}" -d '{"teamId":"P2HHS9CUR6"}' \
  "https://firebase.googleapis.com/v1beta1/projects/$PROJECT/iosApps/$APP?updateMask=teamId" >/dev/null
for attempt in 1 2 3 4 5 6; do
  # A newly enabled API can take a minute to propagate.
  if curl -sf -X PATCH "${H[@]}" -d '{"tokenTtl":"3600s"}' \
      "https://firebaseappcheck.googleapis.com/v1/projects/$PROJECT_NUMBER/apps/$APP/appAttestConfig?updateMask=tokenTtl" >/dev/null; then
    echo "Done. AI chat fix, logging, review window and App Attest are live."
    exit 0
  fi
  echo "  App Check API still propagating; retrying in 20s ($attempt/6)…"; sleep 20
done
echo "Functions deployed and App Check enabled, but App Attest registration failed. Rerun this script in a few minutes." >&2
exit 1
