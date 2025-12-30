class ClassItem {
  ClassItem({
    required this.id,
    required this.name,
    required this.status,
    this.subject,
    this.time,
    this.startTime,
    this.endTime,
    this.startsAt,
    this.days,
    this.professor,
  });

  final int id;
  final String name;
  final String status;
  final String? subject;
  final String? time;
  final String? startTime;
  final String? endTime;
  final DateTime? startsAt;
  final String? days;
  final String? professor;

  bool get isArchived => status.toLowerCase() == 'archived';

  factory ClassItem.fromJson(Map<String, dynamic> json) {
    final startsAtStr = json['starts_at'] as String?;
    final startsAt = startsAtStr == null
        ? null
        : DateTime.tryParse(startsAtStr);

    return ClassItem(
      id: int.tryParse('${json['id'] ?? ''}') ?? 0,
      name: (json['name'] as String?) ?? 'Untitled Class',
      subject: json['subject'] as String?,
      time: json['time'] as String?,
      startTime: json['start_time'] as String?,
      endTime: json['end_time'] as String?,
      startsAt: startsAt,
      days: json['days'] as String?,
      professor: json['professor'] as String?,
      status: (json['status'] as String?) ?? 'active',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'subject': subject,
      'time': time,
      'start_time': startTime,
      'end_time': endTime,
      'starts_at': startsAt?.toIso8601String(),
      'days': days,
      'professor': professor,
      'status': status,
    };
  }

  Map<String, dynamic> toUpdatePayload({String? overrideStatus}) {
    return {
      'id': id,
      'name': name,
      'subject': subject,
      'time': time,
      'start_time': startTime,
      'end_time': endTime,
      'days': days,
      'professor': professor,
      'status': overrideStatus ?? status,
    };
  }
}
