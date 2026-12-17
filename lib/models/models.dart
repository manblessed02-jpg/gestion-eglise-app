/// Modèles de données fortement typés pour l'application Gestion Église.

class ChurchModel {
  final String id;
  final String name;
  final String code;
  final String initials;
  final String? logoUrl;
  final String primaryColor;
  final String accentColor;
  final String backgroundColor;
  final String buttonColor;
  final String menuColor;
  final String iconColor;
  final String activeColor;
  final String cellTerm;
  final String titheMode; // 'nominatif' | 'anonyme'
  final int regularityThresholdDays;
  final int regularityMinPresences;
  final int regularityWindowMeetings;
  final bool requireReportValidation;

  const ChurchModel({
    required this.id,
    required this.name,
    required this.code,
    required this.initials,
    this.logoUrl,
    this.primaryColor = '#0F766E',
    this.accentColor = '#F59E0B',
    this.backgroundColor = '#F8FAFC',
    this.buttonColor = '#0F766E',
    this.menuColor = '#FFFFFF',
    this.iconColor = '#0F766E',
    this.activeColor = '#F59E0B',
    this.cellTerm = 'Cellule',
    this.titheMode = 'nominatif',
    this.regularityThresholdDays = 60,
    this.regularityMinPresences = 4,
    this.regularityWindowMeetings = 8,
    this.requireReportValidation = false,
  });

  bool get isAnonymousTithe => titheMode == 'anonyme';

  /// Vrai si l'église fonctionne avec des cellules / familles.
  bool get usesCells {
    final t = cellTerm.trim().toLowerCase();
    return t.isNotEmpty && t != 'aucune' && t != 'aucun' && t != 'sans';
  }

  factory ChurchModel.fromMap(Map<String, dynamic> m) => ChurchModel(
        id: (m['id'] ?? '').toString(),
        name: (m['name'] ?? 'Mon Église').toString(),
        code: (m['code'] ?? '').toString(),
        initials: (m['initials'] ?? 'EGL').toString(),
        logoUrl: m['logo_url'] as String?,
        primaryColor: (m['primary_color'] ?? '#0F766E').toString(),
        accentColor: (m['accent_color'] ?? '#F59E0B').toString(),
        backgroundColor: (m['background_color'] ?? '#F8FAFC').toString(),
        buttonColor: (m['button_color'] ?? m['primary_color'] ?? '#0F766E').toString(),
        menuColor: (m['menu_color'] ?? '#FFFFFF').toString(),
        iconColor: (m['icon_color'] ?? m['primary_color'] ?? '#0F766E').toString(),
        activeColor: (m['active_color'] ?? m['accent_color'] ?? '#F59E0B').toString(),
        cellTerm: (m['cell_term'] ?? 'Cellule').toString(),
        titheMode: (m['tithe_mode'] ?? 'nominatif').toString(),
        regularityThresholdDays: (m['regularity_threshold_days'] as num?)?.toInt() ?? 60,
        regularityMinPresences: (m['regularity_min_presences'] as num?)?.toInt() ?? 4,
        regularityWindowMeetings: (m['regularity_window_meetings'] as num?)?.toInt() ?? 8,
        requireReportValidation: m['require_report_validation'] == true,
      );
}

class MembershipModel {
  final String id;
  final String churchId;
  final String? userId;
  final String memberCode;
  final String roleCode;
  final String status;
  final String? firstName;
  final String? lastName;
  final String fullName;
  final String? phone;
  final String? email;
  final String? photoUrl;
  final String? bannerUrl;
  final String? gender;
  final String? birthDate;
  final String? addressQuarter;
  final String? commune;
  final String? maritalStatus;
  final int? childrenCount;
  final String? profession;
  final String? integrationDate;
  final String? additionalInfo;
  final bool consentOptionalData;
  final String? cellId;
  final String? cellName;

  const MembershipModel({
    required this.id,
    required this.churchId,
    this.userId,
    required this.memberCode,
    required this.roleCode,
    this.status = 'active',
    this.firstName,
    this.lastName,
    required this.fullName,
    this.phone,
    this.email,
    this.photoUrl,
    this.bannerUrl,
    this.gender,
    this.birthDate,
    this.addressQuarter,
    this.commune,
    this.maritalStatus,
    this.childrenCount,
    this.profession,
    this.integrationDate,
    this.additionalInfo,
    this.consentOptionalData = false,
    this.cellId,
    this.cellName,
  });

  bool get isPastor => roleCode == '01';
  bool get isSecretary => roleCode == '02';
  bool get isTreasurer => roleCode == '04';

  factory MembershipModel.fromMap(Map<String, dynamic> m) {
    final full = (m['full_name'] as String?)?.trim();
    final combined = '${m['first_name'] ?? ''} ${m['last_name'] ?? ''}'.trim();
    return MembershipModel(
      id: (m['id'] ?? '').toString(),
      churchId: (m['church_id'] ?? '').toString(),
      userId: m['user_id'] as String?,
      memberCode: (m['member_code'] ?? '').toString(),
      roleCode: (m['role_code'] ?? '05').toString(),
      status: (m['status'] ?? 'active').toString(),
      firstName: m['first_name'] as String?,
      lastName: m['last_name'] as String?,
      fullName: (full != null && full.isNotEmpty) ? full : (combined.isNotEmpty ? combined : 'Membre'),
      phone: m['phone'] as String?,
      email: m['email'] as String?,
      photoUrl: m['photo_url'] as String?,
      bannerUrl: m['banner_url'] as String?,
      gender: m['gender'] as String?,
      birthDate: m['birth_date'] as String?,
      addressQuarter: m['address_quarter'] as String?,
      commune: m['commune'] as String?,
      maritalStatus: m['marital_status'] as String?,
      childrenCount: (m['children_count'] as num?)?.toInt(),
      profession: m['profession'] as String?,
      integrationDate: m['integration_date'] as String?,
      additionalInfo: m['additional_info'] as String?,
      consentOptionalData: m['consent_optional_data'] == true,
      cellId: m['cell_id'] as String?,
      cellName: m['cell_name'] as String?,
    );
  }
}

class ResponsibilitySessionModel {
  final String id;
  final String churchId;
  final String sessionCode;
  final String responsibilityType;
  final String title;
  final String? departmentId;
  final String? cellId;
  final String responsibleMembershipId;
  final String? responsibleName;
  final bool active;
  final String createdAt;

  const ResponsibilitySessionModel({
    required this.id,
    required this.churchId,
    required this.sessionCode,
    required this.responsibilityType,
    required this.title,
    this.departmentId,
    this.cellId,
    required this.responsibleMembershipId,
    this.responsibleName,
    required this.active,
    required this.createdAt,
  });

  factory ResponsibilitySessionModel.fromMap(Map<String, dynamic> m) =>
      ResponsibilitySessionModel(
        id: (m['id'] ?? '').toString(),
        churchId: (m['church_id'] ?? '').toString(),
        sessionCode: (m['session_code'] ?? '').toString(),
        responsibilityType: (m['responsibility_type'] ?? '').toString(),
        title: (m['title'] ?? m['responsibility_type'] ?? '').toString(),
        departmentId: m['department_id'] as String?,
        cellId: m['cell_id'] as String?,
        responsibleMembershipId: (m['responsible_membership_id'] ?? '').toString(),
        responsibleName: m['responsible_name'] as String?,
        active: m['active'] == true,
        createdAt: (m['created_at'] ?? '').toString(),
      );
}

class DepartmentModel {
  final String id;
  final String name;
  final String? description;
  final String? meetingDay;
  final String? meetingTime;
  final String? location;

  const DepartmentModel({
    required this.id,
    required this.name,
    this.description,
    this.meetingDay,
    this.meetingTime,
    this.location,
  });

  factory DepartmentModel.fromMap(Map<String, dynamic> m) => DepartmentModel(
        id: (m['id'] ?? '').toString(),
        name: (m['name'] ?? '').toString(),
        description: m['description'] as String?,
        meetingDay: m['meeting_day'] as String?,
        meetingTime: m['meeting_time'] as String?,
        location: m['location'] as String?,
      );
}

class CellModel {
  final String id;
  final String name;
  final String? description;
  final String? meetingDay;
  final String? meetingTime;
  final String? location;

  const CellModel({
    required this.id,
    required this.name,
    this.description,
    this.meetingDay,
    this.meetingTime,
    this.location,
  });

  factory CellModel.fromMap(Map<String, dynamic> m) => CellModel(
        id: (m['id'] ?? '').toString(),
        name: (m['name'] ?? '').toString(),
        description: m['description'] as String?,
        meetingDay: m['meeting_day'] as String?,
        meetingTime: m['meeting_time'] as String?,
        location: m['location'] as String?,
      );
}

class VisitorModel {
  final String id;
  final String churchId;
  final String firstName;
  final String lastName;
  final String? phone;
  final String? maritalStatus;
  final String? profession;
  final String firstVisitDate;
  final String? invitedBy;
  final String? addressQuarter;
  final String? commune;
  final String? targetCellId;
  final String status;

  String get fullName => '$firstName $lastName'.trim();

  const VisitorModel({
    required this.id,
    required this.churchId,
    required this.firstName,
    required this.lastName,
    this.phone,
    this.maritalStatus,
    this.profession,
    required this.firstVisitDate,
    this.invitedBy,
    this.addressQuarter,
    this.commune,
    this.targetCellId,
    required this.status,
  });

  factory VisitorModel.fromMap(Map<String, dynamic> m) => VisitorModel(
        id: (m['id'] ?? '').toString(),
        churchId: (m['church_id'] ?? '').toString(),
        firstName: (m['first_name'] ?? '').toString(),
        lastName: (m['last_name'] ?? '').toString(),
        phone: m['phone'] as String?,
        maritalStatus: m['marital_status'] as String?,
        profession: m['profession'] as String?,
        firstVisitDate: (m['first_visit_date'] ?? '').toString(),
        invitedBy: m['invited_by'] as String?,
        addressQuarter: m['address_quarter'] as String?,
        commune: m['commune'] as String?,
        targetCellId: m['target_cell_id'] as String?,
        status: (m['status'] ?? 'provisional').toString(),
      );
}

class WorshipCountModel {
  final String id;
  final String serviceDate;
  final String serviceTitle;
  final int menCount;
  final int womenCount;
  final int childrenCount;
  final int visitorsCount;
  final String? observations;

  int get total => menCount + womenCount + childrenCount + visitorsCount;

  const WorshipCountModel({
    required this.id,
    required this.serviceDate,
    required this.serviceTitle,
    required this.menCount,
    required this.womenCount,
    required this.childrenCount,
    required this.visitorsCount,
    this.observations,
  });

  factory WorshipCountModel.fromMap(Map<String, dynamic> m) => WorshipCountModel(
        id: (m['id'] ?? '').toString(),
        serviceDate: (m['service_date'] ?? '').toString(),
        serviceTitle: (m['service_title'] ?? 'Culte').toString(),
        menCount: (m['men_count'] as num?)?.toInt() ?? 0,
        womenCount: (m['women_count'] as num?)?.toInt() ?? 0,
        childrenCount: (m['children_count'] as num?)?.toInt() ?? 0,
        visitorsCount: (m['visitors_count'] as num?)?.toInt() ?? 0,
        observations: m['observations'] as String?,
      );
}

class FinancialTransactionModel {
  final String id;
  final String txType; // 'income' | 'expense'
  final String category;
  final double amount;
  final String currency;
  final String txDate;
  final String? description;
  final String? receiptUrl;
  final String? memberMembershipId;
  final bool isAnonymousTithe;

  const FinancialTransactionModel({
    required this.id,
    required this.txType,
    required this.category,
    required this.amount,
    this.currency = 'XOF',
    required this.txDate,
    this.description,
    this.receiptUrl,
    this.memberMembershipId,
    this.isAnonymousTithe = false,
  });

  factory FinancialTransactionModel.fromMap(Map<String, dynamic> m) =>
      FinancialTransactionModel(
        id: (m['id'] ?? '').toString(),
        txType: (m['tx_type'] ?? 'income').toString(),
        category: (m['category'] ?? 'offrandes').toString(),
        amount: (m['amount'] as num?)?.toDouble() ?? 0.0,
        currency: (m['currency'] ?? 'XOF').toString(),
        txDate: (m['tx_date'] ?? '').toString(),
        description: m['description'] as String?,
        receiptUrl: m['receipt_url'] as String?,
        memberMembershipId: m['member_membership_id'] as String?,
        isAnonymousTithe: m['is_anonymous_tithe'] == true,
      );
}

/// Contexte d'exécution de la session active (membre ou responsabilité).
class ActiveSessionContext {
  final ChurchModel church;
  final MembershipModel currentMember;
  final String sessionMode; // 'member' | 'responsibility'
  final ResponsibilitySessionModel? activeResponsibility;
  final List<ResponsibilitySessionModel> myResponsibilities;

  const ActiveSessionContext({
    required this.church,
    required this.currentMember,
    required this.sessionMode,
    this.activeResponsibility,
    this.myResponsibilities = const [],
  });

  String get _respTitleLower =>
      (activeResponsibility?.title ?? '').trim().toLowerCase();

  bool get isPastor => currentMember.isPastor;
  bool get isResponsibilityMode => sessionMode == 'responsibility';

  /// Reconnu aussi bien avec le code responsabilité (SEC) que le code personnel (02).
  bool get isSecretary =>
      isPastor ||
      (activeResponsibility?.responsibilityType == 'secretaire') ||
      _respTitleLower.contains('secr') ||
      currentMember.isSecretary;

  bool get isTreasurer =>
      isPastor ||
      (activeResponsibility?.responsibilityType == 'tresorier') ||
      _respTitleLower.contains('trés') ||
      _respTitleLower.contains('tres') ||
      (isResponsibilityMode && currentMember.isTreasurer);

  bool get isUsher =>
      isPastor ||
      activeResponsibility?.responsibilityType == 'ordre_accueil' ||
      _respTitleLower.contains('ordre') ||
      _respTitleLower.contains('accueil') ||
      _respTitleLower.contains('protocole');

  bool get isFollowup =>
      isPastor ||
      activeResponsibility?.responsibilityType == 'suivi_nouveaux' ||
      _respTitleLower.contains('suivi');

  bool get isDeptLeader =>
      isPastor ||
      (activeResponsibility?.responsibilityType == 'departement' &&
          !isFollowup &&
          !isUsher &&
          !isSecretary &&
          !isTreasurer);

  bool get isCellLeader =>
      isPastor || activeResponsibility?.responsibilityType == 'cellule';

  /// Restriction stricte : Ordre et Accueil ne doit JAMAIS relancer les visiteurs.
  bool get canSendFollowupReminders =>
      isPastor || isCellLeader || isDeptLeader || isFollowup;

  bool get canAccessFinances => isPastor || isTreasurer;
  bool get canAccessPastoralNotes => isPastor;
  bool get canManageAnnouncementsAndPlanning => isPastor || isSecretary;
  bool get canManageStructure => isPastor;

  /// L'onglet Annonces est visible uniquement chez le Pasteur et le Secrétaire.
  bool get canViewAnnouncementsTab => isPastor || isSecretary;

  /// Masque l'onglet Membres pour Ordre & Accueil et les membres simples.
  bool get canViewMembersTab =>
      isPastor ||
      isSecretary ||
      isTreasurer ||
      isFollowup ||
      isDeptLeader ||
      isCellLeader;

  /// Lecture seule sur la liste des membres (Trésorier & Suivi des nouveaux).
  bool get isMembersReadOnly =>
      !isPastor && !isSecretary && !isDeptLeader && !isCellLeader;

  /// Le Secrétaire ne fait plus le pointage P/A/E.
  bool get canDoPaeAttendance =>
      isPastor || isCellLeader || isDeptLeader || isFollowup;

  /// Export / impression PDF strictement réservé au Pasteur.
  bool get canExportPdf => isPastor;
}
