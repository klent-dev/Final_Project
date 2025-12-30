class Task {
  Task({
    required this.id,
    required this.title,
    required this.status,
    this.details,
    this.subject,
    this.dueDate,
    this.dueTime,
  });

  final int id;
  final String title;
  final String status;
  final String? details;
  final String? subject;
  final String? dueDate;
  final String? dueTime;

  bool get isDone => status.toLowerCase() == 'done';

  factory Task.fromJson(Map<String, dynamic> json) {
    return Task(
      id: int.tryParse('${json['id'] ?? ''}') ?? 0,
      title: (json['title'] as String?) ?? 'Untitled',
      status: (json['status'] as String?) ?? 'open',
      details: json['details'] as String?,
      subject: json['subject'] as String?,
      dueDate: json['due_date'] as String?,
      dueTime: json['due_time'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'status': status,
      'details': details,
      'subject': subject,
      'due_date': dueDate,
      'due_time': dueTime,
    };
  }

  Map<String, dynamic> toUpdatePayload({String? overrideStatus}) {
    return {
      'id': id,
      'title': title,
      'details': details,
      'subject': subject,
      'due_date': dueDate,
      'due_time': dueTime,
      'status': overrideStatus ?? status,
    };
  }
}
