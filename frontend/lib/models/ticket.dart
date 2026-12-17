import '../utils/enums.dart';

class Doctor {
  Doctor({
    required this.id,
    required this.name,
    required this.phone,
    this.specialty,
  });

  final String id;
  final String name;
  final String phone;
  final String? specialty;

  factory Doctor.fromJson(Map<String, dynamic> json) => Doctor(
        id: json['id'] as String,
        name: json['name'] as String,
        phone: json['phone'] as String,
        specialty: json['specialty'] as String?,
      );
}

class Ticket {
  Ticket({
    required this.id,
    required this.customerName,
    required this.problem,
    required this.doctorName,
    required this.doctorPhone,
    required this.appointmentDate,
    required this.status,
    required this.callCenterId,
    this.doctorId,
    this.callCenterName,
    this.whatsappSentAt,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String customerName;
  final String problem;
  final String? doctorId;
  final String doctorName;
  final String doctorPhone;
  final DateTime appointmentDate;
  final TicketStatus status;
  final String callCenterId;
  final String? callCenterName;
  final DateTime? whatsappSentAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory Ticket.fromJson(Map<String, dynamic> json) => Ticket(
        id: json['id'] as String,
        customerName: json['customer_name'] as String,
        problem: json['problem'] as String,
        doctorId: json['doctor_id'] as String?,
        doctorName: json['doctor_name'] as String,
        doctorPhone: json['doctor_phone'] as String,
        appointmentDate: DateTime.parse(json['appointment_date'] as String),
        status: TicketStatusX.fromApi(json['status'] as String),
        callCenterId: json['call_center_id'] as String,
        callCenterName: json['call_center_name'] as String?,
        whatsappSentAt: json['whatsapp_sent_at'] != null
            ? DateTime.parse(json['whatsapp_sent_at'] as String)
            : null,
        createdAt: json['created_at'] != null
            ? DateTime.parse(json['created_at'] as String)
            : null,
        updatedAt: json['updated_at'] != null
            ? DateTime.parse(json['updated_at'] as String)
            : null,
      );
}
