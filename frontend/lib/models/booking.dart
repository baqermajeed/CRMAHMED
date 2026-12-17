import '../utils/enums.dart';

class Booking {
  Booking({
    required this.id,
    required this.name,
    required this.phone,
    required this.governorate,
    required this.source,
    required this.visitDate,
    required this.status,
    required this.callCenterId,
    this.notes,
    this.callCenterName,
    this.callCenterAvatarUrl,
    this.customerId,
    this.visitType,
    this.approvedAt,
    this.createdAt,
  });

  final String id;
  final String name;
  final String phone;
  final String governorate;
  final BookingSource source;
  final DateTime visitDate;
  final BookingStatus status;
  final String callCenterId;
  final String? notes;
  final String? callCenterName;
  final String? callCenterAvatarUrl;
  final String? customerId;
  final VisitType? visitType;
  final DateTime? approvedAt;
  final DateTime? createdAt;

  /// Actual attendance/confirmation timestamp (for approved bookings).
  DateTime get visitLoggedAt => approvedAt ?? visitDate;

  /// Pending becomes no-show once the appointment time has passed.
  BookingStatus get effectiveStatus {
    if (status != BookingStatus.pending) return status;
    if (DateTime.now().isAfter(visitDate.toLocal())) {
      return BookingStatus.noShow;
    }
    return status;
  }

  /// أول زيارة إن وُجد النوع، وإلا للحجوزات القديمة: بلا ملف زبون بعد.
  bool get isFirstVisit {
    if (visitType != null) return visitType == VisitType.first;
    return customerId == null;
  }

  factory Booking.fromJson(Map<String, dynamic> json) => Booking(
        id: json['id'] as String,
        name: json['name'] as String,
        phone: json['phone'] as String,
        governorate: json['governorate'] as String,
        source: BookingSourceX.fromApi(json['source'] as String),
        visitDate: DateTime.parse(json['visit_date'] as String),
        status: BookingStatusX.fromApi(json['status'] as String),
        callCenterId: json['call_center_id'] as String,
        notes: json['notes'] as String?,
        callCenterName: json['call_center_name'] as String?,
        callCenterAvatarUrl: json['call_center_avatar_url'] as String?,
        customerId: json['customer_id'] as String?,
        visitType: VisitTypeX.fromApi(json['visit_type'] as String?),
        approvedAt: json['approved_at'] != null
            ? DateTime.parse(json['approved_at'] as String)
            : null,
        createdAt: json['created_at'] != null
            ? DateTime.parse(json['created_at'] as String)
            : null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'governorate': governorate,
        'source': source.api,
        'visit_date': visitDate.toUtc().toIso8601String(),
        'status': status.api,
        'call_center_id': callCenterId,
        'notes': notes,
        'call_center_name': callCenterName,
        'call_center_avatar_url': callCenterAvatarUrl,
        'customer_id': customerId,
        'visit_type': visitType?.api,
        'approved_at': approvedAt?.toUtc().toIso8601String(),
        'created_at': createdAt?.toUtc().toIso8601String(),
      };
}
