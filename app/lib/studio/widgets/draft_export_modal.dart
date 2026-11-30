part of '../screens/draft_editor_screen.dart';

enum _ExportKind { learn, pdf }

class _CourseExportModal extends StatefulWidget {
  const _CourseExportModal({
    required this.courseTitle,
    required this.onExportLearn,
    required this.onExportPdf,
    required this.onOpenLocation,
  });

  final String courseTitle;
  final Future<String?> Function() onExportLearn;
  final Future<String?> Function() onExportPdf;
  final Future<void> Function(String path) onOpenLocation;

  @override
  State<_CourseExportModal> createState() => _CourseExportModalState();
}

class _CourseExportModalState extends State<_CourseExportModal> {
  _ExportKind? _activeExport;
  _ExportKind? _completedExport;
  String? _exportPath;
  String? _errorText;
  bool _openingLocation = false;

  bool get _isExporting => _activeExport != null;

  @override
  Widget build(BuildContext context) {
    return Dialog(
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
                        : () => Navigator.of(
                            context,
                          ).pop(_completedExport != null),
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
              _ExportOptionCard(
                icon: Icons.inventory_2_outlined,
                title: 'Download .learn',
                body:
                    'Save the portable course bundle to a location you choose.',
                actionLabel: 'Download .learn',
                busy: _activeExport == _ExportKind.learn,
                disabled: _isExporting,
                completed: _completedExport == _ExportKind.learn,
                onTap: () =>
                    _runExport(_ExportKind.learn, widget.onExportLearn),
              ),
              const SizedBox(height: 14),
              _ExportOptionCard(
                icon: Icons.picture_as_pdf_outlined,
                title: 'Print / Export PDF',
                body:
                    'Create a clean student-facing course document for printing.',
                actionLabel: 'Save PDF',
                busy: _activeExport == _ExportKind.pdf,
                disabled: _isExporting,
                completed: _completedExport == _ExportKind.pdf,
                onTap: () => _runExport(_ExportKind.pdf, widget.onExportPdf),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF1F1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFFFD0D0)),
                  ),
                  child: Text(
                    _errorText!,
                    style: const TextStyle(
                      color: Color(0xFF9B2020),
                      height: 1.4,
                    ),
                  ),
                ),
              ],
              if (_completedExport != null) ...[
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5F5EA),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFBDE4C6)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_outline,
                        color: KaiweColors.green,
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Export complete.',
                          style: TextStyle(fontSize: 15, height: 1.4),
                        ),
                      ),
                      if (_exportPath != null)
                        TextButton.icon(
                          onPressed: _openingLocation ? null : _openLocation,
                          icon: _openingLocation
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.folder_open_outlined),
                          label: const Text('Open location'),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Align(
                alignment: Alignment.centerRight,
                child: KaiwePillButton(
                  label: _completedExport == null ? 'Cancel' : 'Done',
                  icon: _completedExport == null
                      ? Icons.close
                      : Icons.check_outlined,
                  onTap: _isExporting
                      ? () {}
                      : () =>
                            Navigator.of(context).pop(_completedExport != null),
                  horizontalPadding: 24,
                  verticalPadding: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _runExport(
    _ExportKind kind,
    Future<String?> Function() export,
  ) async {
    setState(() {
      _activeExport = kind;
      _errorText = null;
    });

    try {
      final path = await export();
      if (!mounted) return;
      if (path == null) {
        setState(() => _activeExport = null);
        return;
      }
      setState(() {
        _activeExport = null;
        _completedExport = kind;
        _exportPath = path;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _activeExport = null;
        _errorText = 'Export failed: $error';
      });
    }
  }

  Future<void> _openLocation() async {
    final path = _exportPath;
    if (path == null) return;
    setState(() {
      _openingLocation = true;
      _errorText = null;
    });
    try {
      await widget.onOpenLocation(path);
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorText = 'Could not open location: $error');
    } finally {
      if (mounted) setState(() => _openingLocation = false);
    }
  }
}

class _ExportOptionCard extends StatelessWidget {
  const _ExportOptionCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.busy,
    required this.disabled,
    required this.completed,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;
  final String actionLabel;
  final bool busy;
  final bool disabled;
  final bool completed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: completed ? const Color(0xFFF4FAF6) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: completed ? const Color(0xFFBDE4C6) : KaiweColors.line,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: const Color(0xFFE5F5EA),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: KaiweColors.green),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  body,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: KaiweColors.mutedInk,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          KaiwePillButton(
            label: busy ? 'Exporting' : actionLabel,
            icon: busy
                ? Icons.hourglass_top_outlined
                : completed
                ? Icons.check_outlined
                : Icons.file_download_outlined,
            onTap: disabled ? () {} : onTap,
            horizontalPadding: 20,
            verticalPadding: 13,
          ),
        ],
      ),
    );
  }
}
