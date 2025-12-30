class Exam {
  Exam({
    required this.id,
    required this.title,
    required this.examDate,
    this.subject,
    this.examTime,
    this.location,
    this.notes,
    this.status,
  });

  final int id;
  final String title;
  final String examDate;
  final String? subject;
  final String? examTime;
  final String? location;
  final String? notes;
  final String? status;

  factory Exam.fromJson(Map<String, dynamic> json) {
    return Exam(
      id: int.tryParse('${json['id'] ?? ''}') ?? 0,
      title: (json['title'] as String?) ?? 'Untitled',
      subject: json['subject'] as String?,
      examDate: (json['exam_date'] as String?) ?? '',
      examTime: json['exam_time'] as String?,
      location: json['location'] as String?,
      notes: json['notes'] as String?,
      status: json['status'] as String?,
    );
  }

  Map<String, dynamic> toCreatePayload() {
    return {
      'title': title,
      'subject': subject,
      'exam_date': examDate,
      'exam_time': examTime,
      'location': location,
      'notes': notes,
    };
  }
}
