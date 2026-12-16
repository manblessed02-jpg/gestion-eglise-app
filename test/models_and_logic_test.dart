import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_eglise/core/constants.dart';
import 'package:gestion_eglise/models/models.dart';
import 'package:gestion_eglise/services/messaging_service.dart';

void main() {
  group('Gestion Église — Règles métier critiques', () {
    test('Codes de rôle et libellés corrects', () {
      expect(RoleCodes.label('01'), 'Pasteur');
      expect(RoleCodes.label('02'), 'Secrétaire');
      expect(RoleCodes.label('03'), 'Responsable');
      expect(RoleCodes.label('04'), 'Trésorier');
      expect(RoleCodes.label('05'), 'Membre');
    });

    test('Parseur hexadécimal de thème dynamique par Église', () {
      expect(parseHexColor('#0F766E', Colors.black), const Color(0xFF0F766E));
      expect(parseHexColor('#1E3A8A', Colors.black), const Color(0xFF1E3A8A));
      expect(parseHexColor('invalide', Colors.red), Colors.red);
      expect(colorToHex(const Color(0xFF0F766E)), '#0F766E');
    });

    test('Isolation visuelle et mode dîme anonyme/nominatif', () {
      final churchA = ChurchModel.fromMap({
        'id': '111',
        'name': 'Église A',
        'code': 'MEV2026',
        'initials': 'MEV',
        'primary_color': '#0F766E',
        'tithe_mode': 'nominatif',
      });
      final churchB = ChurchModel.fromMap({
        'id': '222',
        'name': 'Église B',
        'code': 'ASG2026',
        'initials': 'ASG',
        'primary_color': '#1E3A8A',
        'tithe_mode': 'anonyme',
      });
      expect(churchA.isAnonymousTithe, isFalse);
      expect(churchB.isAnonymousTithe, isTrue);
      expect(churchA.primaryColor, isNot(churchB.primaryColor));
    });

    test('Restriction stricte : Ordre et Accueil ne peut PAS relancer les visiteurs ni accéder aux finances', () {
      const church = ChurchModel(id: '1', name: 'A', code: 'MEV', initials: 'MEV');
      const member = MembershipModel(id: 'm1', churchId: '1', memberCode: 'MEV-03-0002', roleCode: '03', fullName: 'Jean');
      const usherSession = ResponsibilitySessionModel(
        id: 's1',
        churchId: '1',
        sessionCode: 'MEV-ORD-001',
        responsibilityType: 'ordre_accueil',
        title: 'Ordre et Accueil',
        responsibleMembershipId: 'm1',
        active: true,
        createdAt: '2026-01-01',
      );
      const ctx = ActiveSessionContext(
        church: church,
        currentMember: member,
        sessionMode: 'responsibility',
        activeResponsibility: usherSession,
      );

      expect(ctx.isUsher, isTrue);
      expect(ctx.canSendFollowupReminders, isFalse);
      expect(ctx.canAccessFinances, isFalse);
      expect(ctx.canAccessPastoralNotes, isFalse);
    });

    test('Formatage des liens gratuits WhatsApp et SMS', () {
      expect(MessagingService.cleanPhoneForWhatsApp('0701020304'), '2250701020304');
      final wa = MessagingService.buildWhatsAppUri('0701020304', 'Bonjour');
      expect(wa.toString(), startsWith('https://wa.me/2250701020304?text='));
      final sms = MessagingService.buildSmsUri('+2250701020304', 'Bonjour');
      expect(sms.scheme, 'sms');
    });

    test('Calcul total du comptage global des cultes', () {
      const count = WorshipCountModel(
        id: 'w1',
        serviceDate: '2026-12-13',
        serviceTitle: 'Culte',
        menCount: 40,
        womenCount: 65,
        childrenCount: 25,
        visitorsCount: 10,
      );
      expect(count.total, 140);
    });
  });
}
