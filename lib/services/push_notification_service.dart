import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';

@pragma('vm:entry-point')
Future<void> _firebaseBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {}
}

class PushNotificationService {
  static bool _initialized = false;
  static final FlutterLocalNotificationsPlugin _localPlugin =
      FlutterLocalNotificationsPlugin();
  static const AndroidNotificationChannel _channel =
      AndroidNotificationChannel(
    'gestion_eglise_channel',
    'Notifications Gestion Église',
    description: 'Alertes des messages, plannings et responsabilités.',
    importance: Importance.high,
  );

  static String _safeTopic(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^a-zA-Z0-9\-_.~%]'), '_');
    return cleaned.length > 100 ? cleaned.substring(0, 100) : cleaned;
  }

  static Future<void> initialize() async {
    if (_initialized) return;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(_firebaseBackgroundHandler);

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      await _localPlugin.initialize(
        const InitializationSettings(android: androidInit),
      );
      await _localPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(_channel);

      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        final notif = message.notification;
        if (notif == null) return;
        _localPlugin.show(
          notif.hashCode,
          notif.title ?? 'Gestion Église',
          notif.body ?? '',
          NotificationDetails(
            android: AndroidNotificationDetails(
              _channel.id,
              _channel.name,
              channelDescription: _channel.description,
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
        );
      });

      _initialized = true;
    } catch (_) {
      // L'application reste fonctionnelle même si Firebase n'est pas configuré.
    }
  }

  static Future<void> registerSession(ActiveSessionContext session) async {
    if (!_initialized) {
      await initialize();
    }
    if (!_initialized) return;

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await _saveToken(session, token);
      }

      messaging.onTokenRefresh.listen((newToken) {
        if (newToken.isNotEmpty) {
          _saveToken(session, newToken);
        }
      });

      // Abonnement global église + session personnelle + chaque responsabilité gérée
      await messaging
          .subscribeToTopic(_safeTopic('church_${session.church.id}'));
      await messaging
          .subscribeToTopic(_safeTopic('member_${session.currentMember.id}'));
      for (final r in session.myResponsibilities) {
        if (r.active) {
          await messaging.subscribeToTopic(_safeTopic('resp_${r.id}'));
        }
      }
    } catch (_) {}
  }

  static Future<void> _saveToken(
    ActiveSessionContext session,
    String token,
  ) async {
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return;

      await client.from('device_tokens').upsert(
        {
          'church_id': session.church.id,
          'membership_id': session.currentMember.id,
          'user_id': uid,
          'fcm_token': token,
          'platform': 'android',
          'updated_at': DateTime.now().toIso8601String(),
        },
        onConflict: 'fcm_token',
      );
    } catch (_) {}
  }
}
