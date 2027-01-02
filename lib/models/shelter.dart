import 'package:flutter/material.dart';

class Shelter {
  final String id;
  final String name;
  final String address;
  final double latitude;
  final double longitude;
  final int capacity;
  final int currentOccupancy;
  final String status;
  final double? distance; // Optional field for UI

  /// RQF-434: shelter that new arrivals are being sent to, or null.
  final String? redirectTo;

  Shelter({
    required this.id,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.capacity,
    required this.currentOccupancy,
    required this.status,
    this.distance,
    this.redirectTo,
  });

  int get freePlaces => capacity - currentOccupancy;

  /// RQF-431: the status in words. The database sets it: nearly_full from 85%
  /// of capacity and full at 100%.
  String get statusLabel => switch (status) {
    'open' => 'Open',
    'nearly_full' => 'Nearly Full',
    'full' => 'Full',
    _ => 'Closed',
  };

  /// RQF-431: the same colour for a status on every list and map.
  Color get statusColor => switch (status) {
    'open' => Colors.green.shade700,
    'nearly_full' => Colors.orange.shade800,
    'full' => Colors.red.shade700,
    _ => Colors.grey.shade700,
  };

  /// RQF-434: text for the shelter lists while arrivals are diverted.
  String? diversionNote(Iterable<Shelter> all) {
    if (redirectTo == null) return null;
    final target = all.where((s) => s.id == redirectTo).firstOrNull;
    return 'Arrivals diverted. Please go to '
        '${target?.name ?? 'another shelter'}.';
  }

  // Notice the {double? distance} here
  factory Shelter.fromJson(Map<String, dynamic> json, {double? distance}) {
    return Shelter(
      id: json['id'] ?? '',
      name: json['name'] ?? 'Unknown Shelter',
      address: json['address'] ?? 'No address',
      latitude: (json['latitude'] ?? 0.0).toDouble(),
      longitude: (json['longitude'] ?? 0.0).toDouble(),
      capacity: (json['capacity'] ?? 0).toInt(),
      currentOccupancy: (json['current_occupancy'] ?? 0).toInt(),
      status: json['status'] ?? 'closed',
      distance: distance,
      redirectTo: json['redirect_to'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'address': address,
      'latitude': latitude,
      'longitude': longitude,
      'capacity': capacity,
      'current_occupancy': currentOccupancy,
      'status': status,
      'redirect_to': redirectTo,
    };
  }
}