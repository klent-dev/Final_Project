import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/exam.dart';
import '../repositories/intelliplan_repository.dart';

class ExamsScreen extends StatefulWidget {
  const ExamsScreen({super.key, required this.repo});

  final IntelliPlanRepository repo;

  @override
  State<ExamsScreen> createState() => _ExamsScreenState();
}

class _ExamsScreenState extends State<ExamsScreen> {
  static final _isoDate = DateFormat('yyyy-MM-dd');

  bool _loading = true;
  String? _error;
  List<Exam> _exams = const [];

  final _titleCtrl = TextEditingController();
  final _subjectCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();
  final _timeCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subjectCtrl.dispose();
    _dateCtrl.dispose();
    _timeCtrl.dispose();
    _locationCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final exams = await widget.repo.getExams();
      setState(() {
        _exams = exams;
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _error = 'Failed to load exams.';
        _loading = false;
      });
    }
  }

  List<Exam> get _sorted {
    final list = _exams.toList();
    list.sort((a, b) {
      if (a.examDate != b.examDate) return a.examDate.compareTo(b.examDate);
      final at = (a.examTime ?? '').trim();
      final bt = (b.examTime ?? '').trim();
      if (at.isNotEmpty && bt.isNotEmpty && at != bt) return at.compareTo(bt);
      return b.id.compareTo(a.id);
    });
    return list;
  }

  String _formatTimeAmerican(String? timeStr) {
    if (timeStr == null || timeStr.trim().isEmpty) return '';
    final parts = timeStr.split(':');
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
    final ampm = h >= 12 ? 'PM' : 'AM';
    final displayHour = (h % 12) == 0 ? 12 : (h % 12);
    return '$displayHour:${m.toString().padLeft(2, '0')} $ampm';
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
      initialDate: now,
    );
    if (picked == null) return;
    _dateCtrl.text = _isoDate.format(picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (picked == null) return;
    _timeCtrl.text =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    final date = _dateCtrl.text.trim();

    if (title.isEmpty || date.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Title and Exam Date are required.')),
      );
      return;
    }

    try {
      await widget.repo.createExam(
        title: title,
        subject: _subjectCtrl.text.trim(),
        examDate: date,
        examTime: _timeCtrl.text.trim(),
        location: _locationCtrl.text.trim(),
        notes: _notesCtrl.text.trim(),
      );

      _titleCtrl.clear();
      _subjectCtrl.clear();
      _dateCtrl.clear();
      _timeCtrl.clear();
      _locationCtrl.clear();
      _notesCtrl.clear();

      await _refresh();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Failed to save exam.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final exams = _sorted.take(25).toList();

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _titleCtrl,
                    decoration: const InputDecoration(labelText: 'Title'),
                  ),
                  TextField(
                    controller: _subjectCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Subject (optional)',
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _dateCtrl,
                          readOnly: true,
                          decoration: const InputDecoration(
                            labelText: 'Exam Date',
                          ),
                          onTap: _pickDate,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _timeCtrl,
                          readOnly: true,
                          decoration: const InputDecoration(
                            labelText: 'Exam Time (optional)',
                          ),
                          onTap: _pickTime,
                        ),
                      ),
                    ],
                  ),
                  TextField(
                    controller: _locationCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Location (optional)',
                    ),
                  ),
                  TextField(
                    controller: _notesCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Notes (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: ElevatedButton(
                      onPressed: _submit,
                      child: const Text('Save'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_loading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (_error != null)
                    Text(_error!, style: const TextStyle(color: Colors.red))
                  else if (exams.isEmpty)
                    const Text('No exams to display.')
                  else
                    ...exams.map((x) {
                      final meta = <String>[];
                      if ((x.subject ?? '').trim().isNotEmpty) {
                        meta.add(x.subject!.trim());
                      }
                      if (x.examDate.trim().isNotEmpty) {
                        meta.add(x.examDate.trim());
                      }
                      if ((x.examTime ?? '').trim().isNotEmpty) {
                        meta.add(_formatTimeAmerican(x.examTime));
                      }
                      if ((x.location ?? '').trim().isNotEmpty) {
                        meta.add(x.location!.trim());
                      }

                      return ListTile(
                        title: Text(
                          x.title.trim().isEmpty ? 'Untitled' : x.title.trim(),
                        ),
                        subtitle: meta.isEmpty ? null : Text(meta.join(' • ')),
                      );
                    }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
