const { onDocumentCreated, onDocumentUpdated } = require("firebase-functions/v2/firestore");
const { setGlobalOptions } = require("firebase-functions/v2");
const admin = require("firebase-admin");

// Initialize Firebase Admin with service account
const serviceAccount = require('./service-account.json');

admin.initializeApp({
  credential: admin.credential.cert(serviceAccount),
});

// Set region
setGlobalOptions({ region: "us-central1" });

// Send push notification when a new support message is created
exports.sendSupportNotification = onDocumentCreated("support_messages/{messageId}", async (event) => {
  const snapshot = event.data;
  if (!snapshot) return null;

  const messageData = snapshot.data();
  const userId = messageData.user_id;
  const isUser = messageData.is_user;
  const messageText = messageData.message;

  try {
    if (isUser) {
      // User sent message - send notification to admin
      // Get admin's FCM token from Firestore (assuming admin has a fixed email or we store it somewhere)
      // For now, we'll query for admin users
      const adminQuery = await admin.firestore()
        .collection('users')
        .where('role', '==', 'admin')
        .get();
      
      if (!adminQuery.empty) {
        const adminDocs = adminQuery.docs;
        
        // Send notification to all admins
        for (const adminDoc of adminDocs) {
          const adminData = adminDoc.data();
          const adminFcmToken = adminData.fcm_token;
          
          if (adminFcmToken) {
            const message = {
              notification: {
                title: 'Новое сообщение в поддержку',
                body: messageText,
              },
              token: adminFcmToken,
              data: {
                type: 'support_message',
                user_id: userId,
              },
            };

            try {
              const response = await admin.messaging().send(message);
              console.log('Successfully sent message to admin:', response);
            } catch (error) {
              console.error('Error sending message to admin:', error);
            }
          }
        }
      } else {
        console.log('No admin users found');
      }
    } else {
      // Admin sent message - send notification to user
      const userDoc = await admin.firestore().collection('users').doc(userId).get();
      
      if (userDoc.exists) {
        const userData = userDoc.data();
        const fcmToken = userData.fcm_token;

        if (fcmToken) {
          const message = {
            notification: {
              title: 'Новое сообщение от поддержки',
              body: messageText,
            },
            token: fcmToken,
            data: {
              type: 'support_message',
              user_id: userId,
            },
          };

          // Send the message
          const response = await admin.messaging().send(message);
          console.log('Successfully sent message:', response);
        } else {
          console.log('No FCM token for user:', userId);
        }
      } else {
        console.log('User not found:', userId);
      }
    }
  } catch (error) {
    console.error('Error sending notification:', error);
  }
});

// Send push notification to admin when user verification status changes to pending
exports.sendVerificationNotification = onDocumentUpdated("users/{userId}", async (event) => {
  const snapshot = event.data;
  if (!snapshot) return null;

  const before = snapshot.before.data();
  const after = snapshot.after.data();
  
  const beforeStatus = before ? before.verification_status : null;
  const afterStatus = after ? after.verification_status : null;
  const userName = after ? after.name : 'Пользователь';
  
  // Check if status changed to pending
  if (beforeStatus !== 'pending' && afterStatus === 'pending') {
    try {
      // Get admin's FCM token from Firestore
      const adminQuery = await admin.firestore()
        .collection('users')
        .where('role', '==', 'admin')
        .get();
      
      if (!adminQuery.empty) {
        const adminDocs = adminQuery.docs;
        
        // Send notification to all admins
        for (const adminDoc of adminDocs) {
          const adminData = adminDoc.data();
          const adminFcmToken = adminData.fcm_token;
          
          if (adminFcmToken) {
            const message = {
              notification: {
                title: 'Новая верификация',
                body: `${userName} отправил документы на верификацию`,
              },
              token: adminFcmToken,
              data: {
                type: 'verification_pending',
                user_id: snapshot.after.id,
              },
            };

            try {
              const response = await admin.messaging().send(message);
              console.log('Successfully sent verification notification to admin:', response);
            } catch (error) {
              console.error('Error sending verification notification to admin:', error);
            }
          }
        }
      } else {
        console.log('No admin users found');
      }
    } catch (error) {
      console.error('Error sending verification notification:', error);
    }
  }
});
