#!/bin/bash

# One Room - Send Broadcast Notification Script
# Usage: BROADCAST_SECRET="your-secret" ./send_notification.sh "Title" "Message body"

TITLE="${1:-Test Notification}"
BODY="${2:-This is a test message}"
SECRET="${BROADCAST_SECRET:-}"
URL="https://us-central1-one-room-56ea2.cloudfunctions.net/sendBroadcastHttp"

if [ -z "$SECRET" ]; then
  echo "❌ Error: BROADCAST_SECRET environment variable is required."
  echo "Usage: BROADCAST_SECRET=\"...\" ./send_notification.sh \"Title\" \"Message body\""
  exit 1
fi

echo "📤 Sending notification..."
echo "   Title: $TITLE"
echo "   Body: $BODY"
echo ""

curl -s -X POST "$URL" \
  -H "Content-Type: application/json" \
  -d "{\"title\": \"$TITLE\", \"body\": \"$BODY\", \"secret\": \"$SECRET\"}"

echo ""
echo "✅ Request submitted!"
