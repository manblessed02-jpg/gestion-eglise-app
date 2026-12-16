import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';

/// Couche d'accès complète à Supabase (Auth, PostgREST, RPC atomiques, Storage, Realtime).
class SupabaseService {
  SupabaseClient? get client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  bool get isConfigured => client != null;
  User? get currentUser => client?.auth.currentUser;

  SupabaseClient _requireClient() {
    final c = client;
    if (c == null) {
      throw Exception(
        'Le serveur Supabase n\'est pas encore configuré. Compilez l\'application avec SUPABASE_URL et SUPABASE_ANON_KEY.',
      );
    }
    return c;
  }

  // ==================== AUTH & ÉGLISE ====================

  Future<ChurchModel> findChurch(String codeOrName) async {
    final c = _requireClient();
    final result = await c.rpc('find_church_by_code', params: {'p_code': codeOrName.trim()});
    if (result == null) {
      throw Exception('Aucune Église trouvée avec ce code ou ce nom.');
    }
    return ChurchModel.fromMap(Map<String, dynamic>.from(result as Map));
  }

  Future<void> signIn(String email, String password) async {
    final c = _requireClient();
    await c.auth.signInWithPassword(email: email.trim(), password: password);
  }

  Future<void> signUp(String email, String password) async {
    final c = _requireClient();
    await c.auth.signUp(email: email.trim(), password: password);
  }

  Future<void> signOut() async {
    await client?.auth.signOut();
  }

  Future<Map<String, dynamic>> createChurchWithPastor({
    required String name,
    required String code,
    required String initials,
    required String cellTerm,
    required String titheMode,
    required String pastorFullName,
  }) async {
    final c = _requireClient();
    final res = await c.rpc('create_church_with_pastor', params: {
      'p_name': name.trim(),
      'p_code': code.trim(),
      'p_initials': initials.trim(),
      'p_cell_term': cellTerm.trim(),
      'p_tithe_mode': titheMode,
      'p_pastor_full_name': pastorFullName.trim(),
    });
    return Map<String, dynamic>.from(res as Map);
  }

  Future<ChurchModel> fetchChurch(String churchId) async {
    final c = _requireClient();
    final row = await c.from('churches').select().eq('id', churchId).single();
    return ChurchModel.fromMap(Map<String, dynamic>.from(row));
  }

  Future<void> updateChurchBranding(String churchId, Map<String, dynamic> updates) async {
    final c = _requireClient();
    await c.from('churches').update({
      ...updates,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', churchId);
  }

  Future<MembershipModel?> fetchMyMembership(String churchId) async {
    final c = _requireClient();
    final uid = c.auth.currentUser?.id;
    if (uid == null) return null;
    final rows = await c
        .from('church_memberships')
        .select()
        .eq('church_id', churchId)
        .eq('user_id', uid)
        .limit(1);
    if (rows.isEmpty) return null;
    return MembershipModel.fromMap(Map<String, dynamic>.from(rows.first));
  }

  Future<List<ResponsibilitySessionModel>> fetchMyResponsibilities(String membershipId) async {
    final c = _requireClient();
    final rows = await c
        .from('responsibility_sessions')
        .select()
        .eq('responsible_membership_id', membershipId)
        .eq('active', true)
        .order('created_at', ascending: false);
    return rows.map((e) => ResponsibilitySessionModel.fromMap(Map<String, dynamic>.from(e))).toList();
  }

  Future<Map<String, dynamic>> fetchDashboardStats(String churchId) async {
    final c = _requireClient();
    final res = await c.rpc('get_church_dashboard_stats', params: {'p_church': churchId});
    return Map<String, dynamic>.from(res as Map);
  }

  // ==================== STORAGE ====================

  Future<String> uploadChurchAsset({
    required String churchId,
    required String folder, // 'logos' | 'members' | 'pastors' | 'receipts' | 'reports'
    required String fileName,
    required Uint8List bytes,
    String contentType = 'image/jpeg',
  }) async {
    final c = _requireClient();
    final path = '$churchId/$folder/$fileName';
    await c.storage.from('church-assets').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );
    // URL signée temporaire (bucket privé sécurisé par RLS)
    final signed = await c.storage.from('church-assets').createSignedUrl(path, 60 * 60 * 24 * 30);
    return signed;
  }

  // ==================== MEMBRES & NOTES PASTORALES ====================

  Future<List<MembershipModel>> fetchMembers(String churchId) async {
    final c = _requireClient();
    final rows = await c
        .from('church_memberships')
        .select()
        .eq('church_id', churchId)
        .order('full_name', ascending: true);
    return rows.map((e) => MembershipModel.fromMap(Map<String, dynamic>.from(e))).toList();
  }

  Future<Map<String, dynamic>> registerMemberSafe({
    required String churchId,
    required String firstName,
    required String lastName,
    String? phone,
    String? gender,
    String? addressQuarter,
    String? commune,
    String? maritalStatus,
    int? childrenCount,
    String? profession,
    bool consent = false,
    String? cellId,
    String? departmentId,
  }) async {
    final c = _requireClient();
    final res = await c.rpc('register_member_safe', params: {
      'p_church': churchId,
      'p_first_name': firstName.trim(),
      'p_last_name': lastName.trim(),
      'p_phone': phone?.trim(),
      'p_gender': gender,
      'p_address_quarter': addressQuarter?.trim(),
      'p_commune': commune?.trim(),
      'p_marital_status': maritalStatus?.trim(),
      'p_children_count': childrenCount,
      'p_profession': profession?.trim(),
      'p_consent': consent,
      'p_cell_id': cellId,
      'p_department_id': departmentId,
    });
    return Map<String, dynamic>.from(res as Map);
  }

  Future<void> updateMemberProfile(String membershipId, Map<String, dynamic> updates) async {
    final c = _requireClient();
    await c.from('church_memberships').update({
      ...updates,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', membershipId);
  }

  Future<List<Map<String, dynamic>>> fetchPastoralNotes(String churchId, String membershipId) async {
    final c = _requireClient();
    final rows = await c
        .from('pastoral_notes')
        .select()
        .eq('church_id', churchId)
        .eq('membership_id', membershipId)
        .order('created_at', ascending: false);
    return rows.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> addPastoralNote(String churchId, String membershipId, String note) async {
    final c = _requireClient();
    await c.from('pastoral_notes').insert({
      'church_id': churchId,
      'membership_id': membershipId,
      'note': note.trim(),
      'created_by': c.auth.currentUser!.id,
    });
  }

  // ==================== STRUCTURE : DÉPARTEMENTS, CELLULES, RESPONSABILITÉS ====================

  Future<List<DepartmentModel>> fetchDepartments(String churchId) async {
    final c = _requireClient();
    final rows = await c
        .from('departments')
        .select()
        .eq('church_id', churchId)
        .isFilter('archived_at', null)
        .order('name');
    return rows.map((e) => DepartmentModel.fromMap(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> createDepartment({
    required String churchId,
    required String name,
    String? description,
    String? meetingDay,
    String? meetingTime,
  }) async {
    final c = _requireClient();
    await c.from('departments').insert({
      'church_id': churchId,
      'name': name.trim(),
      'description': description?.trim(),
      'meeting_day': meetingDay?.trim(),
      'meeting_time': meetingTime?.trim(),
    });
  }

  Future<List<CellModel>> fetchCells(String churchId) async {
    final c = _requireClient();
    final rows = await c
        .from('cells')
        .select()
        .eq('church_id', churchId)
        .isFilter('archived_at', null)
        .order('name');
    return rows.map((e) => CellModel.fromMap(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> createCell({
    required String churchId,
    required String name,
    String? location,
    String? meetingDay,
    String? meetingTime,
  }) async {
    final c = _requireClient();
    await c.from('cells').insert({
      'church_id': churchId,
      'name': name.trim(),
      'location': location?.trim(),
      'meeting_day': meetingDay?.trim(),
      'meeting_time': meetingTime?.trim(),
    });
  }

  Future<List<ResponsibilitySessionModel>> fetchAllResponsibilities(String churchId) async {
    final c = _requireClient();
    final rows = await c
        .from('responsibility_sessions')
        .select()
        .eq('church_id', churchId)
        .order('created_at', ascending: false);
    return rows.map((e) => ResponsibilitySessionModel.fromMap(Map<String, dynamic>.from(e))).toList();
  }

  Future<Map<String, dynamic>> assignResponsibility({
    required String churchId,
    required String membershipId,
    required String type,
    String? title,
    String? departmentId,
    String? cellId,
  }) async {
    final c = _requireClient();
    final res = await c.rpc('assign_responsibility', params: {
      'p_church': churchId,
      'p_membership_id': membershipId,
      'p_type': type,
      'p_title': title,
      'p_department_id': departmentId,
      'p_cell_id': cellId,
    });
    return Map<String, dynamic>.from(res as Map);
  }

  Future<void> setResponsibilityActive(String sessionId, bool active, {String? note}) async {
    final c = _requireClient();
    await c.rpc('set_responsibility_active', params: {
      'p_session_id': sessionId,
      'p_active': active,
      'p_note': note,
    });
  }

  Future<void> requestCellTransfer({
    required String churchId,
    required String membershipId,
    required String toCellId,
    String? reason,
  }) async {
    final c = _requireClient();
    await c.from('cell_transfer_requests').insert({
      'church_id': churchId,
      'membership_id': membershipId,
      'to_cell_id': toCellId,
      'reason': reason?.trim(),
      'requested_by': c.auth.currentUser!.id,
    });
  }

  Future<List<Map<String, dynamic>>> fetchPendingTransfers(String churchId) async {
    final c = _requireClient();
    final rows = await c
        .from('cell_transfer_requests')
        .select()
        .eq('church_id', churchId)
        .eq('status', 'pending')
        .order('created_at', ascending: false);
    return rows.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> approveCellTransfer(String requestId, bool approve) async {
    final c = _requireClient();
    await c.rpc('approve_cell_transfer', params: {
      'p_request_id': requestId,
      'p_approve': approve,
    });
  }

  // ==================== PRÉSENCES & COMPTAGE CULTES ====================

  Future<List<WorshipCountModel>> fetchWorshipCounts(String churchId) async {
    final c = _requireClient();
    final rows = await c
        .from('worship_counts')
        .select()
        .eq('church_id', churchId)
        .order('service_date', ascending: false);
    return rows.map((e) => WorshipCountModel.fromMap(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> addWorshipCount({
    required String churchId,
    required String serviceDate,
    required String serviceTitle,
    required int men,
    required int women,
    required int children,
    required int visitors,
    String? observations,
  }) async {
    final c = _requireClient();
    await c.from('worship_counts').insert({
      'church_id': churchId,
      'service_date': serviceDate,
      'service_title': serviceTitle.trim(),
      'men_count': men,
      'women_count': women,
      'children_count': children,
      'visitors_count': visitors,
      'observations': observations?.trim(),
      'recorded_by': c.auth.currentUser!.id,
    });
  }

  Future<void> upsertAttendance({
    required String churchId,
    required String membershipId,
    required String activityType,
    String? activityId,
    required String date,
    required String status,
    String? excuseReason,
  }) async {
    final c = _requireClient();
    await c.rpc('upsert_attendance', params: {
      'p_church': churchId,
      'p_membership_id': membershipId,
      'p_activity_type': activityType,
      'p_activity_id': activityId,
      'p_date': date,
      'p_status': status,
      'p_excuse_reason': excuseReason,
    });
  }

  // ==================== NOUVEAUX VENUS (SUIVI) ====================

  Future<List<VisitorModel>> fetchVisitors(String churchId) async {
    final c = _requireClient();
    final rows = await c
        .from('visitors')
        .select()
        .eq('church_id', churchId)
        .order('first_visit_date', ascending: false);
    return rows.map((e) => VisitorModel.fromMap(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> addVisitor({
    required String churchId,
    required String firstName,
    required String lastName,
    String? phone,
    String? maritalStatus,
    String? profession,
    String? invitedBy,
    String? quarter,
    String? commune,
    required String firstVisitDate,
  }) async {
    final c = _requireClient();
    await c.from('visitors').insert({
      'church_id': churchId,
      'first_name': firstName.trim(),
      'last_name': lastName.trim(),
      'phone': phone?.trim(),
      'marital_status': maritalStatus?.trim(),
      'profession': profession?.trim(),
      'invited_by': invitedBy?.trim(),
      'address_quarter': quarter?.trim(),
      'commune': commune?.trim(),
      'first_visit_date': firstVisitDate,
      'created_by': c.auth.currentUser!.id,
    });
  }

  Future<void> logVisitorFollowup({
    required String churchId,
    required String visitorId,
    required String date,
    required String status,
    String? excuseReason,
  }) async {
    final c = _requireClient();
    await c.from('visitor_followups').upsert({
      'church_id': churchId,
      'visitor_id': visitorId,
      'followup_date': date,
      'status': status,
      'excuse_reason': status == 'E' ? excuseReason?.trim() : null,
      'recorded_by': c.auth.currentUser!.id,
    }, onConflict: 'church_id,visitor_id,followup_date');
  }

  Future<List<Map<String, dynamic>>> fetchRegularVisitors(String churchId) async {
    final c = _requireClient();
    final res = await c.rpc('get_regular_visitors', params: {'p_church': churchId});
    return (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> convertVisitorToMember(String visitorId, String cellId) async {
    final c = _requireClient();
    final res = await c.rpc('convert_visitor_to_member', params: {
      'p_visitor_id': visitorId,
      'p_cell_id': cellId,
    });
    return Map<String, dynamic>.from(res as Map);
  }

  // ==================== FINANCES ====================

  Future<List<FinancialTransactionModel>> fetchTransactions(String churchId) async {
    final c = _requireClient();
    final rows = await c
        .from('financial_transactions')
        .select()
        .eq('church_id', churchId)
        .order('tx_date', ascending: false);
    return rows.map((e) => FinancialTransactionModel.fromMap(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> addTransaction({
    required String churchId,
    required String txType,
    required String category,
    required double amount,
    required String txDate,
    String? description,
    String? receiptUrl,
    String? memberMembershipId,
    bool isAnonymousTithe = false,
  }) async {
    final c = _requireClient();
    await c.from('financial_transactions').insert({
      'church_id': churchId,
      'tx_type': txType,
      'category': category,
      'amount': amount,
      'tx_date': txDate,
      'description': description?.trim(),
      'receipt_url': receiptUrl,
      'member_membership_id': isAnonymousTithe ? null : memberMembershipId,
      'is_anonymous_tithe': isAnonymousTithe,
      'created_by': c.auth.currentUser!.id,
    });
  }

  // ==================== ANNONCES & PLANNING ====================

  Future<List<Map<String, dynamic>>> fetchAnnouncements(String churchId) async {
    final c = _requireClient();
    final rows = await c
        .from('announcements')
        .select()
        .eq('church_id', churchId)
        .order('published_at', ascending: false);
    return rows.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> createAnnouncement({
    required String churchId,
    required String title,
    required String body,
    String priority = 'normal',
    String? expiresAt,
  }) async {
    final c = _requireClient();
    await c.from('announcements').insert({
      'church_id': churchId,
      'title': title.trim(),
      'body': body.trim(),
      'priority': priority,
      'expires_at': expiresAt,
      'created_by': c.auth.currentUser!.id,
    });
  }

  Future<List<Map<String, dynamic>>> fetchPlannings(String churchId) async {
    final c = _requireClient();
    final rows = await c
        .from('service_plannings')
        .select()
        .eq('church_id', churchId)
        .order('service_date', ascending: false);
    return rows.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> createPlanning({
    required String churchId,
    required String serviceDate,
    required String serviceTitle,
    String? leaderMembershipId,
    String? preacherMembershipId,
    String? notes,
  }) async {
    final c = _requireClient();
    await c.from('service_plannings').insert({
      'church_id': churchId,
      'service_date': serviceDate,
      'service_title': serviceTitle.trim(),
      'leader_membership_id': leaderMembershipId,
      'preacher_membership_id': preacherMembershipId,
      'notes': notes?.trim(),
      'created_by': c.auth.currentUser!.id,
    });
  }

  // ==================== RAPPORTS ====================

  Future<List<Map<String, dynamic>>> fetchReports(String churchId) async {
    final c = _requireClient();
    final rows = await c
        .from('reports')
        .select()
        .eq('church_id', churchId)
        .order('report_date', ascending: false);
    return rows.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> submitReport({
    required String churchId,
    required String reportType,
    required String reportDate,
    required String subject,
    String? location,
    required int participantsCount,
    required String summary,
    String? observations,
  }) async {
    final c = _requireClient();
    await c.from('reports').insert({
      'church_id': churchId,
      'report_type': reportType,
      'report_date': reportDate,
      'subject': subject.trim(),
      'location': location?.trim(),
      'participants_count': participantsCount,
      'summary': summary.trim(),
      'observations': observations?.trim(),
      'submitted_by': c.auth.currentUser!.id,
    });
  }

  Future<void> updateReportStatus(String reportId, String status) async {
    final c = _requireClient();
    await c.from('reports').update({
      'status': status,
      'validated_by': status == 'validated' ? c.auth.currentUser!.id : null,
      'validated_at': status == 'validated' ? DateTime.now().toIso8601String() : null,
    }).eq('id', reportId);
  }

  // ==================== DISCUSSIONS REALTIME ====================

  Future<List<Map<String, dynamic>>> fetchConversations(String churchId) async {
    final c = _requireClient();
    final rows = await c
        .from('conversations')
        .select()
        .eq('church_id', churchId)
        .order('created_at', ascending: true);
    return rows.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Stream<List<Map<String, dynamic>>> streamMessages(String conversationId) {
    final c = _requireClient();
    return c
        .from('conversation_messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: true);
  }

  Future<void> sendMessage({
    required String churchId,
    required String conversationId,
    required String senderName,
    String? body,
    String? linkUrl,
    String? linkType,
  }) async {
    final c = _requireClient();
    await c.from('conversation_messages').insert({
      'church_id': churchId,
      'conversation_id': conversationId,
      'sender_user_id': c.auth.currentUser!.id,
      'sender_name': senderName,
      'body': body?.trim(),
      'link_url': linkUrl?.trim(),
      'link_type': linkType,
    });
  }

  // ==================== NOTIFICATIONS & AUDIT ====================

  Future<List<Map<String, dynamic>>> fetchNotifications(String churchId) async {
    final c = _requireClient();
    final rows = await c
        .from('notifications')
        .select()
        .eq('church_id', churchId)
        .order('created_at', ascending: false);
    return rows.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> markNotificationRead(String notificationId) async {
    final c = _requireClient();
    await c.from('notifications').update({'is_read': true}).eq('id', notificationId);
  }

  Future<List<Map<String, dynamic>>> fetchAuditLogs(String churchId) async {
    final c = _requireClient();
    final rows = await c
        .from('audit_logs')
        .select()
        .eq('church_id', churchId)
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map((e) => Map<String, dynamic>.from(e)).toList();
  }
}
