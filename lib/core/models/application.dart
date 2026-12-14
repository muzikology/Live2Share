import 'package:live2share/core/models/student_user.dart';

class Application {
  final int id;
  final int accommodationId;
  final int applicantId;
  final String message;
  final DateTime preferredMoveInDate;
  final String budgetRange;
  final ApplicationStatus status;
  final DateTime createdAt;
  final StudentUser? applicant;
  final String? rejectionReason;
  final ApplicationListing? accommodation;

  const Application({
    required this.id,
    required this.accommodationId,
    required this.applicantId,
    required this.message,
    required this.preferredMoveInDate,
    required this.budgetRange,
    required this.status,
    required this.createdAt,
    this.applicant,
    this.rejectionReason,
    this.accommodation,
  });

  factory Application.fromJson(Map<String, dynamic> json) {
    return Application(
      id: json['id'] as int,
      accommodationId: json['accommodationId'] as int,
      applicantId: json['applicantId'] as int,
      message: (json['message'] as String?) ?? '',
      preferredMoveInDate: DateTime.parse(json['preferredMoveInDate'] as String),
      budgetRange: (json['budgetRange'] as String?) ?? '',
      status: ApplicationStatus.fromString(json['status'] as String),
      createdAt: DateTime.parse(json['createdAt'] as String),
      applicant: json['applicant'] != null
          ? StudentUser.fromJson(json['applicant'] as Map<String, dynamic>)
          : null,
      rejectionReason: json['rejectionReason'] as String?,
      accommodation: json['accommodation'] != null
          ? ApplicationListing.fromJson(json['accommodation'] as Map<String, dynamic>)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'accommodationId': accommodationId,
      'applicantId': applicantId,
      'message': message,
      'preferredMoveInDate': preferredMoveInDate.toIso8601String(),
      'budgetRange': budgetRange,
      'status': status.value,
      'createdAt': createdAt.toIso8601String(),
      'applicant': applicant?.toJson(),
    };
  }
}

/// The slice of a listing returned with `GET /applications/mine`.
class ApplicationListing {
  final int id;
  final String title;
  final String area;
  final String city;
  final double monthlyRent;
  final List<String> images;

  const ApplicationListing({
    required this.id,
    required this.title,
    required this.area,
    required this.city,
    required this.monthlyRent,
    required this.images,
  });

  factory ApplicationListing.fromJson(Map<String, dynamic> json) {
    return ApplicationListing(
      id: json['id'] as int,
      title: (json['title'] as String?) ?? '',
      area: (json['area'] as String?) ?? '',
      city: (json['city'] as String?) ?? '',
      monthlyRent: double.tryParse('${json['monthlyRent']}') ?? 0,
      images: List<String>.from(json['images'] ?? const []),
    );
  }
}

enum ApplicationStatus {
  pending('pending', 'Pending'),
  approved('approved', 'Approved'),
  rejected('rejected', 'Rejected'),
  cancelled('cancelled', 'Cancelled');

  const ApplicationStatus(this.value, this.displayName);

  final String value;
  final String displayName;

  static ApplicationStatus fromString(String value) {
    return ApplicationStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () => ApplicationStatus.pending,
    );
  }
}
