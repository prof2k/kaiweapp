part of '../screens/draft_editor_screen.dart';

class _CourseExportModal extends StatefulWidget {
  const _CourseExportModal({
    required this.courseTitle,
    required this.onExportLearn,
  });

  final String courseTitle;
  final Future<String?> Function() onExportLearn;
  @override
  State<_CourseExportModal> createState() => _CourseExportModalState();
}

class _CourseExportModalState extends State<_CourseExportModal> {
  bool _isExporting = false;
  String? _errorText;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Export course',
                      style: TextStyle(
                        fontFamily: 'Slippery Trial',
                        fontSize: 34,
                        height: 1.05,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _isExporting
                        ? null
                        : () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                widget.courseTitle,
                style: const TextStyle(
                  fontSize: 15,
                  color: KaiweColors.mutedInk,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _isExporting ? null : _runExport,
                child: Text(_isExporting ? 'Exporting…' : 'Download .learn'),
              ),
              if (_errorText case final error?) ...[
                const SizedBox(height: 16),
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _runExport() async {
    setState(() {
      _isExporting = true;
      _errorText = null;
    });
    try {
      final path = await widget.onExportLearn();
      if (!mounted) return;
      if (path != null) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _errorText = 'Export failed: $error');
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }
}
