/// Roles that open the responder app (RQF-357).
///
/// A first responder signs in with Station ID, Member ID and PIN. Dispatchers
/// and team leads use the same responder app; what each role may do is
/// enforced by the database (RLS) and by the dispatch screens.
const Set<String> responderRoles = {
  'first_responder',
  'dispatcher',
  'team_lead',
  'field_responder',
};

bool isResponderRole(Object? role) =>
    role is String && responderRoles.contains(role);
