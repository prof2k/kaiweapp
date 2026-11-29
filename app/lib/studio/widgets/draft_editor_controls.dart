part of '../screens/draft_editor_screen.dart';

class _StepNextButton extends StatelessWidget {
  const _StepNextButton({required this.onTap, this.label = 'Next'});

  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: KaiwePillButton(
        label: label,
        onTap: onTap,
        icon: Icons.arrow_forward,
        horizontalPadding: 52,
        verticalPadding: 22,
      ),
    );
  }
}

class _ReviewDropdown extends StatelessWidget {
  const _ReviewDropdown({this.onTap, super.key});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(26),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 17),
        decoration: BoxDecoration(
          color: KaiweColors.cream,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Row(
          children: [
            const Text('Review'),
            const SizedBox(width: 12),
            SvgPicture.asset(KaiweAssets.caretDown, width: 11),
          ],
        ),
      ),
    );
  }
}

class _CheckBubble extends StatelessWidget {
  const _CheckBubble();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: const BoxDecoration(
        color: KaiweColors.greenSoft,
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.check, color: Color(0xFF45AC64), size: 30),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 16))),
          Text(
            value,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

class _KeyDefinitionsSection extends StatelessWidget {
  const _KeyDefinitionsSection({
    this.title = 'Key Definitions/Summary',
    required this.items,
  });

  final String title;
  final Map<String, String> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.auto_awesome, size: 18, color: KaiweColors.green),
            const SizedBox(width: 10),
            Text(
              title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 18),
        for (final entry in items.entries) ...[
          _definitionRow(entry.key, entry.value),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  static Widget _definitionRow(String term, String definition) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: term,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          TextSpan(text: ': $definition'),
        ],
      ),
      style: const TextStyle(fontSize: 15, height: 1.6),
    );
  }
}

class _HintSection extends StatelessWidget {
  const _HintSection({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SvgPicture.asset(KaiweAssets.hint, width: 20),
            const SizedBox(width: 10),
            const Text('Hint', style: TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          text,
          style: const TextStyle(
            fontSize: 13,
            color: KaiweColors.mutedInk,
            height: 1.6,
          ),
        ),
      ],
    );
  }
}
