import 'package:flutter/material.dart';

import '../features/resident/auth/otp_verify_screen.dart';
import '../features/resident/auth/sign_in_screen.dart';
import '../features/resident/auth/household_profile_screen.dart';
import '../features/resident/auth/sign_up_screen.dart';
import '../features/resident/auth/welcome_screen.dart';
import '../features/resident/sos/sos_form_screen.dart';
import '../features/resident/sos/sos_confirmation_screen.dart';
import '../features/resident/tracking/active_request_screen.dart';
import '../features/resident/dashboard/dashboard_screen.dart';
import '../features/resident/resident_shell.dart';
import '../features/resident/nearby/report_blocked_road_screen.dart';
import '../features/auth/role_selection_screen.dart';
import '../features/responder/auth/biometric_unlock_screen.dart';
import '../features/responder/auth/tactical_login_screen.dart';
import '../features/responder/home/command_center_screen.dart';
import '../features/responder/maps/road_report_screen.dart';
import '../features/responder/maps/tactical_map_screen.dart';
import '../features/responder/offline/sector_map_pack_screen.dart';
import '../features/responder/reports/reports_screen.dart';
import '../features/responder/reports/shift_briefing_screen.dart';
import '../features/responder/requests/case_details_screen.dart';
import '../features/responder/requests/requests_screen.dart';
import '../features/responder/responder_shell.dart';
import '../features/responder/teams/teams_screen.dart';
import '../features/shelter/chat/chat_screen.dart';
import '../features/shelter/deliver/deliver_screen.dart';
import '../features/shelter/home/home_screen.dart';
import '../features/shelter/needs/needs_screen.dart';
import '../features/shelter/pledge/my_pledges_screen.dart';
import '../features/shelter/stock/stock_screen.dart';
import '../features/shelter/auth/phone_login_screen.dart';
import '../features/shelter/shelter_shell.dart';

class AppRoutes {
  AppRoutes._();

  // Authentication
  static const String welcome = '/welcome';
  static const String signUp = '/sign-up';
  static const String signIn = '/sign-in';
  static const String otp = '/otp';
  static const String householdProfile = '/household-profile';
  static const String shelterLogin = '/shelter/login';
  static const String shelter = '/shelter';

  // Main resident navigation
  static const String shell = '/shell';
  static const String resident = '/resident';
  static const String dashboard = '/dashboard';

  // Request help (SOS)
  static const String sosForm = '/sos';
  static const String sosConfirmation = '/sos/confirmation';

  // Active request tracking
  static const String activeRequest = '/tracking/active-request';
  static const String shelterQrPass = '/tracking/shelter-qr-pass';

  // Nearby
  static const String nearby = '/nearby';
  static const String reportBlockedRoad = '/nearby/report-blocked-road';

  // Chatbot and saved emergency topics
  static const String chatbotTab = '/chatbot';
  static const String chatbot = '/chatbot/ask';
  static const String savedTopics = '/chatbot/saved-topics';
  static const String topicDetail = '/chatbot/topic-detail';

  // Offline and sync
  static const String syncStatus = '/offline/sync-status';
  static const String smsUpdate = '/offline/sms-update';
  static const String downloadMyArea = '/offline/download-my-area';

  // Profile and settings
  static const String profile = '/profile';
  static const String householdEdit = '/profile/household';
  static const String emergencyContacts = '/profile/emergency-contacts';
  static const String accessibilitySettings = '/profile/accessibility-settings';

  // First responder
  static const String responderLogin = '/responder/login';
  static const String responderUnlock = '/responder/unlock';
  static const String responder = '/responder';
  static const String responderCommandCenter = '/responder/command-center';
  static const String responderRequests = '/responder/requests';
  static const String responderCaseDetails = '/responder/requests/details';
  static const String responderTacticalMap = '/responder/map';
  static const String responderRoadReport = '/responder/map/road-report';
  static const String responderTeams = '/responder/teams';
  static const String responderReports = '/responder/reports';
  static const String responderShiftBriefing = '/responder/reports/briefing';
  static const String responderSectorMapPack = '/responder/offline/sector-map';

  // Shelter manager (shelterLogin and shelter are listed under Authentication)
  static const String roleSelection = '/role-selection';
  static const String shelterHome = '/shelter/home';
  static const String shelterNeeds = '/shelter/needs';
  static const String shelterStock = '/shelter/stock';
  static const String shelterDeliver = '/shelter/deliver';
  static const String shelterChat = '/shelter/chat';
  static const String shelterPledges = '/shelter/pledges';

  /// Named routes used by MaterialApp in main.dart.
  ///
  /// Routes for screens that are not implemented yet lead to a placeholder.
  /// Replace those builders with the real screen widgets as their Jira stories
  /// are implemented.
  static final Map<String, WidgetBuilder> routes = <String, WidgetBuilder>{
    // Implemented screens
    welcome: (_) => const WelcomeScreen(),
    signUp: (_) => const SignUpScreen(),
    signIn: (_) => const SignInScreen(),
    shelterLogin: (_) => const PhoneLoginScreen(),
    shelter: (_) => const ShelterShell(),
    shell: (_) => const ResidentShell(),
    resident: (_) => const ResidentShell(),

    // Resident screens to be implemented by their assigned Jira stories
    otp: (_) => const OtpVerifyScreen(),
    householdProfile: (_) => const HouseholdProfileScreen(),
    dashboard: (_) => const DashboardScreen(),
    sosForm: (_) => const SosFormScreen(),
    sosConfirmation: (_) => const SosConfirmationScreen(),
    activeRequest: (_) => const ActiveRequestScreen(),
    shelterQrPass: _placeholder('Shelter QR pass'),
    nearby: _placeholder('Help around you'),
    reportBlockedRoad: (_) => const ReportBlockedRoadScreen(),
    chatbotTab: _placeholder('Ask ResQFlood'),
    chatbot: _placeholder('Ask the AI assistant'),
    savedTopics: _placeholder('Saved emergency topics'),
    topicDetail: _placeholder('Emergency topic details'),
    syncStatus: _placeholder('Sync status'),
    smsUpdate: _placeholder('Emergency SMS update'),
    downloadMyArea: _placeholder('Download my area'),
    profile: _placeholder('Resident profile'),
    householdEdit: _placeholder('Edit household profile'),
    emergencyContacts: _placeholder('Emergency contacts'),
    accessibilitySettings: _placeholder('Accessibility settings'),

    // First responder screens (placeholders until their Jira stories land)
    responderLogin: (_) => const TacticalLoginScreen(),
    responderUnlock: (_) => const BiometricUnlockScreen(),
    responder: (_) => const ResponderShell(),
    responderCommandCenter: (_) => const CommandCenterScreen(),
    responderRequests: (_) => const RequestsScreen(),
    responderCaseDetails: (_) => const CaseDetailsScreen(),
    responderTacticalMap: (_) => const TacticalMapScreen(),
    responderRoadReport: (_) => const RoadReportScreen(),
    responderTeams: (_) => const TeamsScreen(),
    responderReports: (_) => const ReportsScreen(),
    responderShiftBriefing: (_) => const ShiftBriefingScreen(),
    responderSectorMapPack: (_) => const SectorMapPackScreen(),

    // Shelter manager screens (placeholders until their Jira stories land).
    // ManagerPendingApprovalScreen is not a named route: AuthGate builds it
    // because it needs the approval status and callbacks.
    roleSelection: (_) => const RoleSelectionScreen(),
    shelterHome: (_) => const HomeScreen(),
    shelterNeeds: (_) => const NeedsScreen(),
    shelterStock: (_) => const StockScreen(),
    shelterDeliver: (_) => const DeliverScreen(),
    shelterChat: (_) => const ChatScreen(),
    shelterPledges: (_) => const MyPledgesScreen(),
  };

  static WidgetBuilder _placeholder(String title) {
    return (_) => _RoutePlaceholderScreen(title: title);
  }
}

class _RoutePlaceholderScreen extends StatelessWidget {
  const _RoutePlaceholderScreen({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'This screen is a placeholder. Its feature will be implemented '
            'in its assigned Jira story.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
