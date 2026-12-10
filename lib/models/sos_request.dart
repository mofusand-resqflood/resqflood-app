class SosRequest {
final String emergencyType;
final String description;
final String location;
final int peopleAffected;
final bool medicalEmergency;
final DateTime createdAt;

final String? id;
final String? residentId;
final String status;
final int? lastKnownEtaMinutes;
final DateTime? updatedAt;
final String? waterDepth;

// GPS coordinates are read from the server request.
// They are deliberately excluded from the offline tracking cache.
final double? latitude;
final double? longitude;

final bool isCached;
final DateTime? lastConfirmedAt;

const SosRequest({
required this.emergencyType,
required this.description,
required this.location,
required this.peopleAffected,
required this.medicalEmergency,
required this.createdAt,
this.id,
this.residentId,
this.status = 'pending',
this.lastKnownEtaMinutes,
this.updatedAt,
this.waterDepth,
this.latitude,
this.longitude,
this.isCached = false,
this.lastConfirmedAt,
});

static const Set<String> activeStatuses = {
'pending',
'acknowledged',
'assigned',
'on_the_way',
'on_scene',
'transporting',
};

static const Set<String> completedStatuses = {
'rescued',
'closed',
'cancelled',
};

bool get isActive => id != null && activeStatuses.contains(status);

bool get hasGpsLocation => latitude != null && longitude != null;

String get statusLabel {
switch (status) {
case 'pending':
return 'Request received';
case 'acknowledged':
return 'Request acknowledged';
case 'assigned':
return 'Response team assigned';
case 'on_the_way':
return 'Team on the way';
case 'on_scene':
return 'Team at your location';
case 'transporting':
return 'Transport in progress';
case 'rescued':
return 'Rescue completed';
case 'closed':
return 'Request closed';
case 'cancelled':
return 'Request cancelled';
default:
return 'Request status unavailable';
}
}

String get etaLabel {
final eta = lastKnownEtaMinutes;
if (eta == null) return 'ETA not available yet';
if (eta == 0) return 'Less than 1 minute';
if (eta == 1) return 'About 1 minute';
return 'About $eta minutes';
}

SosRequest withServerConfirmation({DateTime? confirmedAt}) {
return SosRequest(
emergencyType: emergencyType,
description: description,
location: location,
peopleAffected: peopleAffected,
medicalEmergency: medicalEmergency,
createdAt: createdAt,
id: id,
residentId: residentId,
status: status,
lastKnownEtaMinutes: lastKnownEtaMinutes,
updatedAt: updatedAt,
waterDepth: waterDepth,
latitude: latitude,
longitude: longitude,
isCached: false,
lastConfirmedAt: confirmedAt ?? DateTime.now(),
);
}

SosRequest asCached() {
return SosRequest(
emergencyType: emergencyType,
description: description,
location: location,
peopleAffected: peopleAffected,
medicalEmergency: medicalEmergency,
createdAt: createdAt,
id: id,
residentId: residentId,
status: status,
lastKnownEtaMinutes: lastKnownEtaMinutes,
updatedAt: updatedAt,
waterDepth: waterDepth,
latitude: latitude,
longitude: longitude,
isCached: true,
lastConfirmedAt: lastConfirmedAt,
);
}

factory SosRequest.fromJson(
Map<String, dynamic> json, {
bool fromCache = false,
}) {
DateTime parseDate(dynamic value, DateTime fallback) {
if (value == null) return fallback;
return DateTime.tryParse(value.toString()) ?? fallback;
}

int? parseInt(dynamic value) {
if (value == null) return null;
if (value is int) return value;
return int.tryParse(value.toString());
}

double? parseDouble(dynamic value) {
if (value == null) return null;
if (value is num) return value.toDouble();
return double.tryParse(value.toString());
}

final now = DateTime.now();
final created = parseDate(json['created_at'], now);

return SosRequest(
id: json['id']?.toString(),
residentId: json['resident_id']?.toString(),
emergencyType:
(json['help_type'] ?? json['emergency_type'] ?? 'Emergency')
.toString(),
description: (json['description'] ?? '').toString(),
location: (json['location'] ?? '').toString(),
peopleAffected:
