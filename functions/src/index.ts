import * as admin from 'firebase-admin';
import * as functions from 'firebase-functions';

admin.initializeApp();
const db = admin.firestore();
const messaging = admin.messaging();

// Helper: build topic name for a room
const roomTopic = (roomId: string) => `room_${roomId}`;

// Helper: send to room topic with common data routing (used for broadcasts only)
async function sendToRoom(roomId: string, title: string, body: string, data: Record<string, string>) {
  const topic = roomTopic(roomId);
  const message: admin.messaging.Message = {
    topic,
    notification: { title, body },
    data: {
      roomId,
      ...Object.fromEntries(Object.entries(data).map(([k, v]) => [k, String(v)])),
    },
    android: { priority: 'high', notification: { channelId: 'one_room_channel' } },
    apns: { payload: { aps: { sound: 'default' } } },
  };
  await messaging.send(message);
}

interface TokenEntry {
  token: string;
  ref: admin.firestore.DocumentReference;
}

const DEAD_TOKEN_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

// Helper: fetch deduplicated FCM tokens + doc refs for a user (so dead tokens can be pruned)
async function getUserTokenEntries(uid: string): Promise<TokenEntry[]> {
  const snap = await db.collection('users').doc(uid).collection('tokens').get();
  const seen = new Set<string>();
  const entries: TokenEntry[] = [];
  for (const d of snap.docs) {
    const token = (d.data().token as string) || '';
    if (!token || seen.has(token)) continue;
    seen.add(token);
    entries.push({ token, ref: d.ref });
  }
  return entries;
}

async function pruneDeadTokensFromResponse(
  entries: TokenEntry[],
  resp: admin.messaging.BatchResponse,
) {
  const deletes: Promise<any>[] = [];
  resp.responses.forEach((r, idx) => {
    if (!r.success && r.error && DEAD_TOKEN_CODES.has(r.error.code)) {
      const ref = entries[idx]?.ref;
      if (ref) {
        deletes.push(ref.delete().catch(() => {}));
      }
    }
  });
  if (deletes.length > 0) {
    await Promise.all(deletes);
  }
}

// Helper: send to a set of tokens in chunks and auto-prune dead tokens
async function sendToTokens(entries: TokenEntry[], title: string, body: string, data: Record<string, string>) {
  const size = 500;
  for (let i = 0; i < entries.length; i += size) {
    const chunk = entries.slice(i, i + size);
    if (!chunk.length) continue;
    const message: admin.messaging.MulticastMessage = {
      tokens: chunk.map((e) => e.token),
      notification: { title, body },
      data: Object.fromEntries(Object.entries(data).map(([k, v]) => [k, String(v)])),
      android: { priority: 'high', notification: { channelId: 'one_room_channel' } },
      apns: { payload: { aps: { sound: 'default' } } },
    };
    const resp = await messaging.sendEachForMulticast(message);
    await pruneDeadTokensFromResponse(chunk, resp);
  }
}

// Helper: send notification to all room members EXCEPT the sender
async function sendToRoomExceptSender(
  roomId: string,
  senderUid: string | null | undefined,
  title: string,
  body: string,
  data: Record<string, string>
) {
  try {
    // Get room members
    const roomDoc = await db.collection('rooms').doc(roomId).get();
    const roomData = roomDoc.data();
    if (!roomData) return;

    const members: string[] = roomData.members || [];
    
    // Filter out the sender
    const recipients = senderUid ? members.filter((uid: string) => uid !== senderUid) : members;
    
    if (recipients.length === 0) return;

    // Determine notification type from data
    const notificationType = data.type || '';
    
    // Collect tokens for recipients who have the relevant notification setting enabled
    const allTokens: TokenEntry[] = [];
    for (const uid of recipients) {
      // Check user's notification preferences
      const userDoc = await db.collection('users').doc(uid).get();
      const userData = userDoc.data();
      
      if (!userData) continue;
      
      // Check master notification toggle first
      const notificationsEnabled = userData.notificationsEnabled ?? true;
      if (!notificationsEnabled) continue;
      
      // Check specific notification preferences based on type
      let shouldSendToUser = true;
      
      if (notificationType === 'chat' || notificationType === 'chat_message') {
        // Check chat notifications setting
        shouldSendToUser = userData.chatNotificationsEnabled ?? true;
      } else if (notificationType === 'expense' || 
                 notificationType.startsWith('expense_')) {
        // Check expense/payment alerts setting
        shouldSendToUser = userData.expensePaymentAlertsEnabled ?? true;
      } else if (notificationType === 'task' || 
                 notificationType.startsWith('task_')) {
        // Check task reminders setting
        shouldSendToUser = userData.taskRemindersEnabled ?? true;
      }
      
      if (!shouldSendToUser) continue;
      
      // If user wants this type of notification, get their tokens
      const tokens = await getUserTokenEntries(uid);
      allTokens.push(...tokens);
    }

    if (allTokens.length === 0) return;

    // Send to collected tokens
    await sendToTokens(allTokens, title, body, data);
  } catch (error) {
    console.error('Error sending to room except sender:', error);
  }
}

// CHAT: on new message -> notify room members except sender
export const onChatCreated = functions.firestore
  .document('rooms/{roomId}/chats/{chatId}')
  .onCreate(async (snap: admin.firestore.DocumentSnapshot, ctx: functions.EventContext) => {
    const roomId = ctx.params.roomId as string;
    const data = snap.data() as Record<string, any>;
    const type = (data.type as string) || 'text';
    const senderUid = data.senderId || data.uid || data.createdBy;

    // Resolve room name for better UX
    let roomName = 'Room';
    try {
      const roomDoc = await db.collection('rooms').doc(roomId).get();
      roomName = (roomDoc.data()?.name as string) || 'Room';
    } catch {}

    // Compose body preview
    let body = '';
    if (type === 'text' && data.text) body = String(data.text).slice(0, 120);
    else if (type === 'image') body = 'Sent a photo';
    else if (type === 'video') body = 'Sent a video';
    else if (type === 'audio') body = 'Sent an audio message';
    else if (type === 'poll') body = `Started a poll: ${data.pollQuestion ?? ''}`.trim();
    else if (type === 'reminder') body = 'Sent a payment reminder';
    else if (type === 'link') body = `Shared a link to ${data.linkType ?? 'an item'}`;
    else body = 'New message';

    // Send to all room members EXCEPT the sender
    await sendToRoomExceptSender(roomId, senderUid, `💬 New message in ${roomName}`, body, {
      type: 'chat',
      roomId,
      roomName,
      screen: 'chat',
    });
  });

// COMMUNITY: on new direct message in Friends section -> notify recipient with custom message tone
export const onDirectMessageCreated = functions.firestore
  .document('community_direct_chats/{chatId}/messages/{messageId}')
  .onCreate(async (snap: admin.firestore.DocumentSnapshot, ctx: functions.EventContext) => {
    const chatId = ctx.params.chatId as string;
    const data = snap.data() as Record<string, any>;
    const senderUid = (data.senderUid as string) || '';
    const text = data.text && String(data.text).trim().length > 0
      ? String(data.text).trim().slice(0, 150)
      : (data.mediaType === 'video'
          ? '🎥 Sent a video'
          : (data.mediaUrl ? '📷 Sent a photo' : 'Sent a message'));

    // Retrieve chat thread details to find the recipient
    const chatDoc = await db.collection('community_direct_chats').doc(chatId).get();
    const chatData = chatDoc.data();
    if (!chatData || !Array.isArray(chatData.memberUids)) return;

    const recipientUid = chatData.memberUids.find((uid: string) => uid !== senderUid);
    if (!recipientUid) return;

    const senderName = chatData.memberNames?.[senderUid] || 'Roomie';
    const senderGender = chatData.memberGenders?.[senderUid] || 'unspecified';
    const senderAvatar = chatData.memberAvatars?.[senderUid] || null;

    // Fetch recipient tokens
    const tokenEntries = await getUserTokenEntries(recipientUid);
    if (!tokenEntries.length) return;

    // Send push notification with custom channel and sound
    const size = 500;
    for (let i = 0; i < tokenEntries.length; i += size) {
      const chunk = tokenEntries.slice(i, i + size);
      if (!chunk.length) continue;
      const message: admin.messaging.MulticastMessage = {
        tokens: chunk.map((e) => e.token),
        notification: {
          title: `💬 ${senderName}`,
          body: text,
        },
        data: {
          type: 'direct_chat',
          chatId,
          messageId: snap.id,
          senderUid,
          senderName,
          senderGender,
          senderAvatar: senderAvatar || '',
          screen: 'direct_chat',
        },
        android: {
          priority: 'high',
          notification: {
            channelId: 'community_chat_channel',
            sound: 'message_tone',
          },
        },
        apns: {
          payload: {
            aps: {
              sound: 'message_tone.wav',
            },
          },
        },
      };
      const resp = await messaging.sendEachForMulticast(message);
      await pruneDeadTokensFromResponse(chunk, resp);
    }
    console.log(`💬 Direct message notification sent from ${senderName} to ${recipientUid}`);
  });

// COMMUNITY FRIEND REQUESTS: on create -> notify recipient via FCM push
export const onFriendRequestCreated = functions.firestore
  .document('community_friend_requests/{requestId}')
  .onCreate(async (snap: admin.firestore.DocumentSnapshot) => {
    const data = snap.data() as Record<string, any> | undefined;
    if (!data || data.status !== 'pending') return;

    const toUid = (data.toUid as string) || '';
    const fromUid = (data.fromUid as string) || '';
    const fromName = (data.fromName as string) || 'Someone';
    if (!toUid || toUid === fromUid) return;

    // Respect recipient's notification preferences
    try {
      const userDoc = await db.collection('users').doc(toUid).get();
      const userData = userDoc.data();
      if (userData) {
        const pushEnabled = userData.notificationsEnabled ?? true;
        const communityEnabled = userData.communityNotificationsEnabled ?? true;
        if (!pushEnabled || !communityEnabled) return;
      }
    } catch {}

    const tokenEntries = await getUserTokenEntries(toUid);
    if (!tokenEntries.length) return;

    await sendToTokens(
      tokenEntries,
      '👋 Connection Request',
      `${fromName} sent you a connection request!`,
      {
        type: 'friend_request',
        roomId: 'community',
        senderUid: fromUid,
        senderName: fromName,
        screen: 'community',
      },
    );
  });

// EXPENSES: on create/update/delete -> notify room members except the one who made the change
export const onExpenseCreated = functions.firestore
  .document('rooms/{roomId}/expenses/{expenseId}')
  .onCreate(async (snap: admin.firestore.DocumentSnapshot, ctx: functions.EventContext) => {
    const roomId = ctx.params.roomId as string;
    const data = snap.data() as Record<string, any>;
    const description = (data.description as string) || 'an expense';
    const amount = data.amount != null ? Number(data.amount) : undefined;
    const currency = '₹';
    const senderUid = data.paidBy || data.createdBy || data.uid;

    // Resolve room name
    let roomName = 'Room';
    try {
      const roomDoc = await db.collection('rooms').doc(roomId).get();
      roomName = (roomDoc.data()?.name as string) || 'Room';
    } catch {}

    const body = amount != null ? `Added "${description}" - ${currency}${amount.toFixed(2)}` : `Added "${description}"`;
    await sendToRoomExceptSender(roomId, senderUid, `💰 New expense in ${roomName}`, body, {
      type: 'expense',
      roomId,
      roomName,
      screen: 'expenses',
      action: 'created',
    });
  });

export const onExpenseUpdated = functions.firestore
  .document('rooms/{roomId}/expenses/{expenseId}')
  .onUpdate(async (
    change: functions.Change<admin.firestore.DocumentSnapshot>,
    ctx: functions.EventContext,
  ) => {
    const roomId = ctx.params.roomId as string;
    const before = (change.before.data() || {}) as Record<string, any>;
    const after = (change.after.data() || {}) as Record<string, any>;

    // Skip push notifications ONLY when triggered by onRoomAutoCategorize
    const beforeKeys = Object.keys(before);
    const afterKeys = Object.keys(after);
    const allKeys = new Set([...beforeKeys, ...afterKeys]);
    const changedKeys = [...allKeys].filter(
      (k) => JSON.stringify(before[k]) !== JSON.stringify(after[k]),
    );
    const isAutoCategorizeOnly =
      changedKeys.includes('autoCategorizedAt') &&
      changedKeys.every((k) => k === 'category' || k === 'autoCategorizedAt');
    if (changedKeys.length === 0 || isAutoCategorizeOnly) {
      return;
    }

    const description = (after.description as string) || 'an expense';
    const senderUid = after.updatedBy || after.paidBy || after.createdBy || after.uid;

    let roomName = 'Room';
    try {
      const roomDoc = await db.collection('rooms').doc(roomId).get();
      roomName = (roomDoc.data()?.name as string) || 'Room';
    } catch {}

    await sendToRoomExceptSender(roomId, senderUid, `✏️ Expense updated in ${roomName}`, `Updated "${description}"`, {
      type: 'expense',
      roomId,
      roomName,
      screen: 'expenses',
      action: 'updated',
    });
  });

export const onExpenseDeleted = functions.firestore
  .document('rooms/{roomId}/expenses/{expenseId}')
  .onDelete(async (snap: admin.firestore.DocumentSnapshot, ctx: functions.EventContext) => {
    const roomId = ctx.params.roomId as string;
    const data = snap.data() as Record<string, any> | undefined;
    const description = (data?.description as string) || 'an expense';
    // For deletes, we might not know who deleted - send to all members
    // The delete is usually tracked in activity logs if needed
    const senderUid = data?.deletedBy || data?.paidBy || data?.createdBy;

    let roomName = 'Room';
    try {
      const roomDoc = await db.collection('rooms').doc(roomId).get();
      roomName = (roomDoc.data()?.name as string) || 'Room';
    } catch {}

    await sendToRoomExceptSender(roomId, senderUid, `🗑️ Expense deleted in ${roomName}`, `Deleted "${description}"`, {
      type: 'expense',
      roomId,
      roomName,
      screen: 'expenses',
      action: 'deleted',
    });
  });

// TASKS: on create/update/delete -> notify room members except the one who made the change
export const onTaskCreated = functions.firestore
  .document('rooms/{roomId}/tasks/{taskId}')
  .onCreate(async (snap: admin.firestore.DocumentSnapshot, ctx: functions.EventContext) => {
    const roomId = ctx.params.roomId as string;
    const data = snap.data() as Record<string, any>;
    const title = (data.title as string) || (data.name as string) || 'Task';
    const senderUid = data.createdBy || data.assignedTo || data.uid;

    let roomName = 'Room';
    try {
      const roomDoc = await db.collection('rooms').doc(roomId).get();
      roomName = (roomDoc.data()?.name as string) || 'Room';
    } catch {}

    await sendToRoomExceptSender(roomId, senderUid, `✅ New task in ${roomName}`, `Created "${title}"`, {
      type: 'task',
      roomId,
      roomName,
      screen: 'tasks',
      action: 'created',
    });
  });

export const onTaskUpdated = functions.firestore
  .document('rooms/{roomId}/tasks/{taskId}')
  .onUpdate(async (
    change: functions.Change<admin.firestore.DocumentSnapshot>,
    ctx: functions.EventContext,
  ) => {
    const roomId = ctx.params.roomId as string;
    const after = change.after.data() as Record<string, any>;
    const title = (after.title as string) || (after.name as string) || 'Task';
    const senderUid = after.updatedBy || after.createdBy || after.assignedTo || after.uid;

    let roomName = 'Room';
    try {
      const roomDoc = await db.collection('rooms').doc(roomId).get();
      roomName = (roomDoc.data()?.name as string) || 'Room';
    } catch {}

    await sendToRoomExceptSender(roomId, senderUid, `✏️ Task updated in ${roomName}`, `Updated "${title}"`, {
      type: 'task',
      roomId,
      roomName,
      screen: 'tasks',
      action: 'updated',
    });
  });

export const onTaskDeleted = functions.firestore
  .document('rooms/{roomId}/tasks/{taskId}')
  .onDelete(async (snap: admin.firestore.DocumentSnapshot, ctx: functions.EventContext) => {
    const roomId = ctx.params.roomId as string;
    const data = snap.data() as Record<string, any> | undefined;
    const title = (data?.title as string) || (data?.name as string) || 'Task';
    const senderUid = data?.deletedBy || data?.createdBy;

    let roomName = 'Room';
    try {
      const roomDoc = await db.collection('rooms').doc(roomId).get();
      roomName = (roomDoc.data()?.name as string) || 'Room';
    } catch {}

    await sendToRoomExceptSender(roomId, senderUid, `🗑️ Task deleted in ${roomName}`, `Deleted "${title}"`, {
      type: 'task',
      roomId,
      roomName,
      screen: 'tasks',
      action: 'deleted',
    });
  });

// SCHEDULED: daily reminders for taskInstances due today
// Runs every day at 08:00 UTC. Adjust as needed.
export const dailyTaskReminders = functions.pubsub
  .schedule('0 8 * * *')
  .timeZone('UTC')
  .onRun(async () => {
    const today = new Date();
    const start = new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth(), today.getUTCDate(), 0, 0, 0));
    const end = new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth(), today.getUTCDate() + 1, 0, 0, 0));

    // Single collectionGroup query instead of scanning every room + subcollection
    const tasksSnap = await db
      .collectionGroup('taskInstances')
      .where('scheduledDate', '>=', admin.firestore.Timestamp.fromDate(start))
      .where('scheduledDate', '<', admin.firestore.Timestamp.fromDate(end))
      .get();

    if (tasksSnap.empty) return null;

    // Group by roomId -> assignee uid -> task titles
    const byRoomAndUser = new Map<string, Map<string, string[]>>();
    for (const d of tasksSnap.docs) {
      const roomId = d.ref.parent.parent?.id;
      if (!roomId) continue;
      const data = d.data() as any;
      const uid = data.assignedTo as string | undefined;
      if (!uid) continue;
      const title = (data.taskTitle as string) || (data.title as string) || 'Task';

      let byUser = byRoomAndUser.get(roomId);
      if (!byUser) {
        byUser = new Map<string, string[]>();
        byRoomAndUser.set(roomId, byUser);
      }
      const arr = byUser.get(uid) ?? [];
      arr.push(title);
      byUser.set(uid, arr);
    }

    const userEnabledCache = new Map<string, boolean>();
    const userTokensCache = new Map<string, TokenEntry[]>();

    for (const [roomId, byUser] of byRoomAndUser.entries()) {
      let roomName = 'Room';
      try {
        const roomDoc = await db.collection('rooms').doc(roomId).get();
        roomName = (roomDoc.data()?.name as string) || 'Room';
      } catch {}

      for (const [uid, titles] of byUser.entries()) {
        let enabled = userEnabledCache.get(uid);
        if (enabled === undefined) {
          const userDoc = await db.collection('users').doc(uid).get();
          const userData = userDoc.data();
          const notificationsEnabled = userData?.notificationsEnabled ?? true;
          const taskRemindersEnabled = userData?.taskRemindersEnabled ?? true;
          enabled = Boolean(userData) && notificationsEnabled && taskRemindersEnabled;
          userEnabledCache.set(uid, enabled);
        }
        if (!enabled) continue;

        let tokens = userTokensCache.get(uid);
        if (!tokens) {
          tokens = await getUserTokenEntries(uid);
          userTokensCache.set(uid, tokens);
        }
        if (!tokens.length) continue;

        const body = titles.length === 1
          ? `Don't forget: "${titles[0]}" in ${roomName}`
          : `You have ${titles.length} tasks today in ${roomName}`;
        await sendToTokens(tokens, '⏰ Task reminder', body, {
          type: 'task',
          screen: 'my_tasks',
          roomId,
          roomName,
          action: 'reminder',
        });
      }
    }

    return null;
  });

// =============================================
// BROADCAST NOTIFICATIONS (Admin/Announcements)
// =============================================

// =============================================
// SECURITY HELPERS (RATE LIMITING & CORS)
// =============================================

const ALLOWED_CORS_ORIGINS = new Set<string>([
  'https://oneroom.living',
  'https://www.oneroom.living',
  'https://one-room-2c1a6.web.app',
  'https://one-room-2c1a6.firebaseapp.com',
]);

/**
 * Firestore-backed fixed-window rate limiter.
 * Returns true if the request is allowed, false if the limit was exceeded.
 */
async function checkRateLimit(
  key: string,
  maxRequests: number,
  windowMs: number
): Promise<boolean> {
  const safeKey = key.replace(/[^a-zA-Z0-9_-]/g, '_').slice(0, 120);
  const ref = db.collection('rate_limits').doc(safeKey);
  const now = Date.now();

  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const data = snap.data();

    if (!snap.exists || !data || typeof data.windowStart !== 'number' || now - data.windowStart >= windowMs) {
      tx.set(ref, {
        count: 1,
        windowStart: now,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      return true;
    }

    const currentCount = typeof data.count === 'number' ? data.count : 0;
    if (currentCount >= maxRequests) {
      return false;
    }

    tx.update(ref, {
      count: currentCount + 1,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    return true;
  });
}

function getClientIp(req: functions.https.Request): string {
  const forwarded = req.headers['x-forwarded-for'];
  if (typeof forwarded === 'string' && forwarded.trim().length > 0) {
    return forwarded.split(',')[0].trim();
  }
  return req.ip || 'unknown';
}

async function logAdminAction(
  action: string,
  actor: string,
  details: Record<string, unknown>
): Promise<void> {
  try {
    await db.collection('admin_audit_logs').add({
      action,
      actor,
      details,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
  } catch (err) {
    console.error('Failed to write admin audit log:', err);
  }
}

/**
 * Send a broadcast notification to all users
 * Restricted strictly to authenticated admin users
 */
export const sendBroadcastNotification = functions.https.onCall(
  async (data: { title: string; body: string; imageUrl?: string }, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError('unauthenticated', 'User must be authenticated');
    }

    const callerUid = context.auth.uid;
    const allowed = await checkRateLimit(`broadcast_user_${callerUid}`, 5, 60 * 60 * 1000);
    if (!allowed) {
      throw new functions.https.HttpsError(
        'resource-exhausted',
        'Rate limit exceeded. Maximum 5 broadcasts per hour.'
      );
    }

    const userDoc = await db.collection('users').doc(callerUid).get();
    const userData = userDoc.data();
    const isAdmin = Boolean(userData?.isAdmin || context.auth.token?.admin);

    if (!isAdmin) {
      throw new functions.https.HttpsError('permission-denied', 'Only administrators can send broadcasts');
    }

    const { title, body, imageUrl } = data;

    if (!title || !body) {
      throw new functions.https.HttpsError('invalid-argument', 'Title and body are required');
    }

    const message: admin.messaging.Message = {
      topic: 'all_users',
      notification: {
        title,
        body,
        ...(imageUrl && { imageUrl }),
      },
      data: {
        type: 'broadcast',
        screen: 'dashboard',
      },
      android: {
        priority: 'high',
        notification: {
          channelId: 'one_room_channel',
          ...(imageUrl && { imageUrl }),
        },
      },
      apns: {
        payload: {
          aps: { sound: 'default' },
        },
      },
    };

    await messaging.send(message);
    await logAdminAction('sendBroadcastNotification', callerUid, {
      title,
      hasImage: Boolean(imageUrl),
    });
    console.log(`📢 Broadcast sent by ${callerUid}: "${title}"`);
    return { success: true, message: 'Broadcast sent to all users' };
  }
);

/**
 * Send notification to a specific room
 * Restricted strictly to verified members of that room
 */
export const sendRoomNotification = functions.https.onCall(
  async (data: { roomId: string; title: string; body: string }, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError('unauthenticated', 'User must be authenticated');
    }

    const allowed = await checkRateLimit(`room_notif_${context.auth.uid}`, 20, 10 * 60 * 1000);
    if (!allowed) {
      throw new functions.https.HttpsError(
        'resource-exhausted',
        'Rate limit exceeded. Please wait before sending more notifications.'
      );
    }

    const { roomId, title, body } = data;

    if (!roomId || !title || !body) {
      throw new functions.https.HttpsError('invalid-argument', 'roomId, title, and body are required');
    }

    // Verify caller is an active member of this room
    const roomDoc = await db.collection('rooms').doc(roomId).get();
    const roomData = roomDoc.data();
    if (!roomData || !Array.isArray(roomData.members) || !roomData.members.includes(context.auth.uid)) {
      throw new functions.https.HttpsError('permission-denied', 'Only members of this room can send room notifications');
    }

    await sendToRoom(roomId, title, body, {
      type: 'announcement',
      roomId,
      screen: 'dashboard',
    });

    return { success: true, message: `Notification sent to room ${roomId}` };
  }
);

/**
 * HTTP endpoint for sending broadcasts (useful for external tools/scripts)
 * POST /sendBroadcast with JSON body: { "title": "...", "body": "...", "secret": "your-secret" }
 */
export const sendBroadcastHttp = functions.https.onRequest(async (req, res) => {
  // Strict CORS headers (allowlisted origins only)
  const origin = req.headers.origin;
  if (origin) {
    if (ALLOWED_CORS_ORIGINS.has(origin)) {
      res.set('Access-Control-Allow-Origin', origin);
      res.set('Vary', 'Origin');
    } else {
      res.status(403).send('Origin not allowed');
      return;
    }
  }

  if (req.method === 'OPTIONS') {
    res.set('Access-Control-Allow-Methods', 'POST');
    res.set('Access-Control-Allow-Headers', 'Content-Type');
    res.status(204).send('');
    return;
  }

  if (req.method !== 'POST') {
    res.status(405).send('Method not allowed');
    return;
  }

  // Per-IP rate limiting (5 requests per hour)
  const clientIp = getClientIp(req);
  const allowed = await checkRateLimit(`broadcast_http_${clientIp}`, 5, 60 * 60 * 1000);
  if (!allowed) {
    res.status(429).json({ error: 'Too many requests. Please try again later.' });
    return;
  }

  const { title, body, secret } = req.body;

  // Secret must be configured in environment variables and match
  const expectedSecret = process.env.BROADCAST_SECRET;
  if (!expectedSecret || typeof expectedSecret !== 'string' || expectedSecret.length < 16) {
    res.status(500).send('Server broadcast secret is not configured or insecure');
    return;
  }

  if (!secret || secret !== expectedSecret) {
    res.status(403).send('Invalid or unauthorized secret');
    return;
  }

  if (!title || !body) {
    res.status(400).send('Title and body are required');
    return;
  }

  const message: admin.messaging.Message = {
    topic: 'all_users',
    notification: { title, body },
    data: { type: 'broadcast', screen: 'dashboard' },
    android: { priority: 'high', notification: { channelId: 'one_room_channel' } },
    apns: { payload: { aps: { sound: 'default' } } },
  };

  await messaging.send(message);
  await logAdminAction('sendBroadcastHttp', `ip:${clientIp}`, { title });
  res.status(200).json({ success: true, message: 'Broadcast sent' });
});

// =============================================================================
// ONE-TIME SERVER-SIDE AUTO-CATEGORIZATION FOR OLD ROOMS
// Runs in the cloud when `autoCategorizedAt` is set on `rooms/{roomId}`,
// so it completes even if the user closes the app immediately.
// Updates ONLY `category` (no audit logs, no push notifications).
// =============================================================================

const AUTO_CATEGORIES = [
  'Food',
  'Snacks',
  'Groceries',
  'Utilities',
  'Rent',
  'Transport',
  'Health',
  'Shopping',
  'Electronics',
  'Maintenance',
  'Stationery',
  'Fitness',
  'Trips',
  'Entertainment',
  'Cleaning',
  'Other',
];

const KEYWORD_CATEGORY_MAP: Record<string, string[]> = {
  Food: ['biryani', 'lunch', 'dinner', 'breakfast', 'meal', 'thali', 'roti', 'paratha', 'dosa', 'idli', 'zomato', 'swiggy', 'restaurant', 'hotel', 'tiffin', 'food', 'chicken', 'mutton', 'fish', 'paneer', 'khana', 'nashta', 'poha', 'upma', 'chole', 'rajma', 'kadai'],
  Snacks: ['pizza', 'burger', 'roll', 'rolls', 'kathi roll', 'frankie', 'shawarma', 'momos', 'samosa', 'kachori', 'pakora', 'chaat', 'panipuri', 'golgappa', 'vada pav', 'pav bhaji', 'sandwich', 'fries', 'noodles', 'maggi', 'pasta', 'nuggets', 'snack', 'snacks', 'chai', 'tea', 'coffee', 'cold coffee', 'cafe', 'juice', 'lassi', 'shake', 'ice cream', 'cake', 'pastry', 'donut', 'mithai', 'sweets', 'chips', 'namkeen', 'kurkure', 'fast food'],
  Groceries: ['milk', 'doodh', 'bread', 'egg', 'eggs', 'anda', 'ande', 'rice', 'chawal', 'atta', 'flour', 'maida', 'besan', 'suji', 'dal', 'lentils', 'oil', 'tel', 'ghee', 'butter', 'makhan', 'curd', 'dahi', 'sugar', 'cheeni', 'salt', 'namak', 'spice', 'masala', 'haldi', 'mirch', 'jeera', 'onion', 'pyaz', 'potato', 'aloo', 'tomato', 'tamatar', 'vegetable', 'vegetables', 'veggies', 'sabzi', 'bhaji', 'fruit', 'fruits', 'fal', 'apple', 'banana', 'kela', 'mango', 'aam', 'papaya', 'papeeta', 'grocery', 'groceries', 'kirana', 'ration', 'blinkit', 'zepto', 'instamart', 'bigbasket', 'dmart', 'supermarket', 'biscuit', 'biscuits', 'water bottle', 'water', 'pani', 'paani', 'bisleri'],
  Utilities: ['electricity', 'electric', 'power', 'bijli', 'light bill', 'wifi', 'internet', 'broadband', 'fiber', 'jiofiber', 'airtel', 'recharge', 'mobile bill', 'gas', 'cylinder', 'lpg', 'water bill', 'pani bill', 'bill', 'utility', 'utilities', 'dth', 'cable', 'inverter'],
  Rent: ['rent', 'kiraya', 'room rent', 'house rent', 'flat rent', 'pg', 'hostel', 'deposit', 'security deposit', 'maintenance', 'society', 'brokerage', 'lease'],
  Transport: ['uber', 'ola', 'rapido', 'auto', 'rickshaw', 'cab', 'taxi', 'bus', 'metro', 'train', 'ticket', 'petrol', 'diesel', 'fuel', 'cng', 'parking', 'toll', 'bike', 'scooter', 'commute', 'fare', 'bhada'],
  Health: ['medicine', 'dawa', 'dawai', 'tablet', 'syrup', 'paracetamol', 'dolo', 'crocin', 'pharmacy', 'medical', 'doctor', 'clinic', 'hospital', 'checkup', 'blood test', 'bandage', 'first aid', 'dettol', 'ors', 'vitamin'],
  Shopping: ['clothes', 'kapde', 'shirt', 'tshirt', 'jeans', 'shoes', 'chappal', 'slipper', 'sandal', 'bag', 'backpack', 'watch', 'perfume', 'deo', 'cream', 'lotion', 'amazon', 'flipkart', 'myntra', 'meesho', 'shopping', 'gift', 'bedsheet', 'pillow', 'towel', 'curtain', 'umbrella'],
  Electronics: ['laptop', 'phone', 'mobile', 'charger', 'cable', 'adapter', 'earphone', 'earphones', 'headphone', 'headphones', 'airpods', 'powerbank', 'mouse', 'keyboard', 'pendrive', 'ssd', 'router', 'extension board', 'bulb', 'led', 'fan', 'cooler', 'heater', 'kettle', 'iron', 'mixer', 'fridge', 'tv', 'speaker', 'battery'],
  Maintenance: ['repair', 'plumber', 'electrician', 'carpenter', 'painter', 'ac service', 'ro service', 'filter', 'key', 'lock', 'tala', 'paint', 'hardware', 'pipe', 'tap', 'nal', 'switch', 'socket', 'wiring', 'furniture', 'mattress', 'pest control'],
  Stationery: ['book', 'books', 'kitab', 'notebook', 'copy', 'register', 'pen', 'pencil', 'stationery', 'xerox', 'photocopy', 'printout', 'printing', 'tuition', 'coaching', 'course', 'udemy', 'coursera', 'exam', 'library', 'assignment', 'notes', 'office', 'coworking', 'desk', 'chair', 'courier', 'folder', 'file', 'whiteboard', 'marker', 'webcam', 'mic'],
  Fitness: ['gym', 'fitness', 'membership', 'protein', 'whey', 'creatine', 'supplement', 'yoga', 'badminton', 'cricket', 'football', 'turf', 'sports', 'swimming', 'dumbbell'],
  Trips: ['trip', 'travel', 'vacation', 'holiday', 'tour', 'flight', 'irctc', 'redbus', 'makemytrip', 'goibibo', 'oyo', 'hotel booking', 'stay', 'trek', 'camping', 'outing', 'picnic'],
  Entertainment: ['movie', 'cinema', 'pvr', 'inox', 'bookmyshow', 'netflix', 'prime', 'hotstar', 'spotify', 'youtube', 'subscription', 'game', 'gaming', 'bowling', 'party', 'concert', 'park'],
  Cleaning: ['broom', 'mop', 'pocha', 'jhadu', 'detergent', 'surf', 'tide', 'ariel', 'vim', 'dishwash', 'bartan', 'harpic', 'lizol', 'phenyl', 'sanitizer', 'soap', 'sabun', 'handwash', 'shampoo', 'toothpaste', 'manjan', 'brush', 'toilet paper', 'tissue', 'garbage bag', 'kachra', 'dustbin', 'cleaner', 'cleaning', 'safai', 'laundry', 'dhobi', 'maid', 'kaamwali', 'wash'],
};

function toProductDocId(normalized: string): string {
  const cleaned = normalized
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '');
  if (cleaned.length >= 2) {
    return cleaned.slice(0, 100);
  }
  return Buffer.from(normalized, 'utf8')
    .toString('base64url')
    .replace(/=/g, '')
    .slice(0, 100);
}

function matchKeywordCategory(normalized: string): string {
  for (const [cat, keywords] of Object.entries(KEYWORD_CATEGORY_MAP)) {
    for (const kw of keywords) {
      const escaped = kw.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
      if (new RegExp(`\\b${escaped}\\b`).test(normalized)) {
        return cat;
      }
    }
  }
  return 'Other';
}

async function classifyWithVertexAiServer(
  normalized: string,
  accessToken: string,
): Promise<string> {
  const projectId = process.env.GCLOUD_PROJECT || 'one-room-2c1a6';
  const prompt =
    `Classify the Indian household/roommate expense "${normalized}" ` +
    `(which may be in English, Hindi, Hinglish/Romanized Hindi, or a common Indian item/brand) ` +
    `into exactly ONE of these categories: ${AUTO_CATEGORIES.join(', ')}. ` +
    'Note: raw ingredients/fruits/vegetables/spices/water/kirana items = Groceries; ' +
    'cooked meals/lunch/dinner/thali/tiffin/restaurant = Food; ' +
    'fast food/pizza/burger/rolls/momos/samosa/chai/coffee/chips/snacks = Snacks; ' +
    'medicines/doctor/pharmacy/checkup = Health; ' +
    'clothes/footwear/personal shopping/bedding = Shopping; ' +
    'laptop/phone/charger/appliances/bulbs = Electronics; ' +
    'plumber/electrician/repairs/hardware = Maintenance; ' +
    'books/notes/xerox/printouts/tuition/office supplies/desk/courier = Stationery; ' +
    'gym/protein/sports/turf/yoga = Fitness; ' +
    'weekend trips/flights/trains/hotel stays = Trips; ' +
    'cleaning supplies/maid/laundry/toiletries = Cleaning; ' +
    'electricity/gas/wifi/recharge/bills = Utilities; ' +
    'room rent/maintenance/PG = Rent; ' +
    'auto/cab/metro/petrol/travel = Transport; ' +
    'movies/OTT/games/outing = Entertainment. ' +
    'Always choose the most relevant category from that exact list (use Other only if none fit). ' +
    'Reply with only the single category name and nothing else.';

  for (const modelName of ['gemini-3.5-flash-lite', 'gemini-4-hydrogen']) {
    try {
      const url = `https://aiplatform.googleapis.com/v1/projects/${projectId}/locations/global/publishers/google/models/${modelName}:generateContent`;
      const resp = await fetch(url, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${accessToken}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          contents: [{ role: 'user', parts: [{ text: prompt }] }],
          generationConfig: { temperature: 0, maxOutputTokens: 64 },
        }),
      });
      if (!resp.ok) continue;
      const json = (await resp.json()) as any;
      const text = (
        json?.candidates?.[0]?.content?.parts?.[0]?.text || ''
      )
        .trim()
        .toLowerCase();
      for (const cat of AUTO_CATEGORIES) {
        if (cat === 'Other') continue;
        if (text === cat.toLowerCase() || text.includes(cat.toLowerCase())) {
          return cat;
        }
      }
      return 'Other';
    } catch {
      // Try fallback model
    }
  }
  return 'Other';
}

export const onRoomAutoCategorize = functions
  .runWith({ timeoutSeconds: 540, memory: '512MB' })
  .firestore.document('rooms/{roomId}')
  .onUpdate(async (
    change: functions.Change<admin.firestore.DocumentSnapshot>,
    ctx: functions.EventContext,
  ) => {
    const before = change.before.data() || {};
    const after = change.after.data() || {};

    // Only run once when autoCategorizedAt transitions from unset -> set
    if (before.autoCategorizedAt || !after.autoCategorizedAt) {
      return;
    }

    const roomId = ctx.params.roomId as string;
    const expensesSnap = await db
      .collection('rooms')
      .doc(roomId)
      .collection('expenses')
      .where('category', '==', 'Other')
      .get();

    if (expensesSnap.empty) return;

    const sessionCache = new Map<string, string>();
    let cachedToken: string | null = null;
    const updates: Array<{ id: string; category: string }> = [];

    for (const doc of expensesSnap.docs) {
      const desc = ((doc.data().description as string) || '').trim();
      const normalized = desc.toLowerCase().replace(/\s+/g, ' ');
      if (normalized.length < 2) continue;

      let cat = sessionCache.get(normalized) || 'Other';

      // 1. Built-in keywords
      if (cat === 'Other') {
        cat = matchKeywordCategory(normalized);
      }

      // 2. Room override + global product_categories DB
      const docId = toProductDocId(normalized);
      if (cat === 'Other' && docId.length >= 2) {
        try {
          const overrideDoc = await db
            .collection('rooms')
            .doc(roomId)
            .collection('category_overrides')
            .doc(docId)
            .get();
          const overrideCat = overrideDoc.data()?.category as string | undefined;
          if (overrideCat && AUTO_CATEGORIES.includes(overrideCat) && overrideCat !== 'Other') {
            cat = overrideCat;
          }
        } catch {}
      }

      if (cat === 'Other' && docId.length >= 2) {
        try {
          const globalDoc = await db
            .collection('product_categories')
            .doc(docId)
            .get();
          const globalCat = globalDoc.data()?.category as string | undefined;
          if (globalCat && AUTO_CATEGORIES.includes(globalCat) && globalCat !== 'Other') {
            cat = globalCat;
          }
        } catch {}
      }

      // 3. AI fallback if still 'Other'
      if (
        cat === 'Other' &&
        normalized.length <= 40 &&
        /[a-zA-Z\u0900-\u097F]{2,}/.test(normalized)
      ) {
        if (!cachedToken) {
          try {
            const tokenObj = await admin.credential
              .applicationDefault()
              .getAccessToken();
            cachedToken = tokenObj.access_token;
          } catch {}
        }
        if (cachedToken) {
          cat = await classifyWithVertexAiServer(normalized, cachedToken);
          if (cat !== 'Other' && docId.length >= 2 && normalized.length <= 60) {
            try {
              await db
                .collection('product_categories')
                .doc(docId)
                .set(
                  {
                    name: normalized,
                    category: cat,
                    source: 'ai',
                    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
                  },
                  { merge: true },
                );
            } catch {}
          }
        }
      }

      sessionCache.set(normalized, cat);
      if (cat !== 'Other') {
        updates.push({ id: doc.id, category: cat });
      }
    }

    // Batch-update expenses (only `category` + `autoCategorizedAt` -> no audit logs, no push notifications)
    const col = db.collection('rooms').doc(roomId).collection('expenses');
    for (let i = 0; i < updates.length; i += 400) {
      const chunk = updates.slice(i, i + 400);
      const batch = db.batch();
      for (const u of chunk) {
        batch.update(col.doc(u.id), {
          category: u.category,
          autoCategorizedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }
  });

const ALLOWED_WEB_ORIGINS = new Set([
  'https://oneroom.living',
  'https://www.oneroom.living',
  'https://oneroom.app',
  'https://www.oneroom.app',
  'https://one-room-2c1a6.web.app',
  'https://one-room-2c1a6.firebaseapp.com',
  'http://localhost:5173',
  'http://127.0.0.1:5173',
]);

const AI_USER_DAILY_LIMIT = 20;
const AI_USER_MINUTE_LIMIT = 5;
const AI_USER_COOLDOWN_MS = 2000;
const AI_GLOBAL_DAILY_LIMIT = 2000;

async function checkAndConsumeAiQuota(uid: string): Promise<boolean> {
  const today = new Date().toISOString().slice(0, 10); // UTC YYYY-MM-DD
  const currentMinute = new Date().toISOString().slice(0, 16); // UTC YYYY-MM-DDTHH:MM
  const nowMs = Date.now();
  const userRef = db.collection('ai_rate_limits').doc(uid);
  const globalRef = db.collection('ai_rate_limits').doc('_global');

  return db.runTransaction(async (tx) => {
    const [userSnap, globalSnap] = await Promise.all([
      tx.get(userRef),
      tx.get(globalRef),
    ]);

    const globalData = globalSnap.data() || {};
    const globalCount =
      globalData.date === today ? Number(globalData.count || 0) : 0;
    if (globalCount >= AI_GLOBAL_DAILY_LIMIT) {
      return false;
    }

    const userData = userSnap.data() || {};
    const lastCallMs = Number(userData.lastCallMs || 0);
    if (nowMs - lastCallMs < AI_USER_COOLDOWN_MS) {
      return false;
    }

    const minuteCount =
      userData.minuteKey === currentMinute ? Number(userData.minuteCount || 0) : 0;
    if (minuteCount >= AI_USER_MINUTE_LIMIT) {
      return false;
    }

    const userCount =
      userData.date === today ? Number(userData.count || 0) : 0;
    if (userCount >= AI_USER_DAILY_LIMIT) {
      return false;
    }

    tx.set(
      userRef,
      {
        date: today,
        count: userCount + 1,
        minuteKey: currentMinute,
        minuteCount: minuteCount + 1,
        lastCallMs: nowMs,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
    tx.set(
      globalRef,
      {
        date: today,
        count: globalCount + 1,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
    return true;
  });
}

/**
 * Authenticated, rate-limited HTTP fallback for single-item AI category prediction
 * (used on Web or when client-side App Check / Play Integrity is unavailable).
 */
export const predictExpenseCategory = functions
  .runWith({ maxInstances: 10, timeoutSeconds: 15, memory: '256MB' })
  .https.onRequest(async (req, res) => {
    const origin = req.headers.origin;
    if (origin && ALLOWED_WEB_ORIGINS.has(origin)) {
      res.set('Access-Control-Allow-Origin', origin);
      res.set('Vary', 'Origin');
    }
    res.set('Access-Control-Allow-Methods', 'POST, OPTIONS');
    res.set('Access-Control-Allow-Headers', 'Content-Type, Authorization');

    if (req.method === 'OPTIONS') {
      if (origin && !ALLOWED_WEB_ORIGINS.has(origin)) {
        res.status(403).send('Forbidden');
        return;
      }
      res.status(204).send('');
      return;
    }

    if (req.method !== 'POST') {
      res.status(405).json({ error: 'Method not allowed' });
      return;
    }

    if (origin && !ALLOWED_WEB_ORIGINS.has(origin)) {
      res.status(403).json({ error: 'Origin not allowed' });
      return;
    }

    const authHeader = req.headers.authorization || '';
    if (!authHeader.startsWith('Bearer ')) {
      res.status(401).json({ error: 'Unauthorized' });
      return;
    }

    const idToken = authHeader.slice(7).trim();
    let uid: string;
    try {
      const decoded = await admin.auth().verifyIdToken(idToken);
      uid = decoded.uid;
    } catch {
      res.status(401).json({ error: 'Invalid auth token' });
      return;
    }

    const rawName = String(req.body?.name || '').trim();
    const normalized = rawName
      .toLowerCase()
      .replace(/["'`\r\n\t\\]/g, ' ')
      .replace(/\s+/g, ' ')
      .trim();
    if (
      normalized.length < 2 ||
      normalized.length > 60 ||
      !/[a-zA-Z\u0900-\u097F]{2,}/.test(normalized)
    ) {
      res.json({ category: 'Other' });
      return;
    }

    let cat = matchKeywordCategory(normalized);
    const docId = toProductDocId(normalized);

    if (cat === 'Other' && docId.length >= 2) {
      try {
        const globalDoc = await db
          .collection('product_categories')
          .doc(docId)
          .get();
        const globalCat = globalDoc.data()?.category as string | undefined;
        if (globalCat && AUTO_CATEGORIES.includes(globalCat) && globalCat !== 'Other') {
          cat = globalCat;
        }
      } catch {}
    }

    const isShortProductName =
      normalized.length <= 35 &&
      normalized.split(' ').length <= 4 &&
      !rawName.includes('?') &&
      !rawName.includes('!');

    if (cat === 'Other' && isShortProductName) {
      const allowed = await checkAndConsumeAiQuota(uid);
      if (!allowed) {
        res.status(429).json({
          error: 'Rate limit exceeded. Try again later.',
          category: 'Other',
        });
        return;
      }
      try {
        const tokenObj = await admin.credential
          .applicationDefault()
          .getAccessToken();
        if (tokenObj.access_token) {
          cat = await classifyWithVertexAiServer(
            normalized,
            tokenObj.access_token,
          );
          if (cat !== 'Other' && docId.length >= 2) {
            await db
              .collection('product_categories')
              .doc(docId)
              .set(
                {
                  name: normalized,
                  category: cat,
                  source: 'ai',
                  updatedAt: admin.firestore.FieldValue.serverTimestamp(),
                },
                { merge: true },
              );
          }
        }
      } catch {}
    }

    res.json({ category: cat });
  });
