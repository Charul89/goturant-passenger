import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../core/theme/app_theme.dart';
import '../models/passenger_models.dart';
import '../state/passenger_controller.dart';

class PassengerAiAssistantSheet extends StatefulWidget {
  const PassengerAiAssistantSheet({super.key});

  static Future<void> open(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const PassengerAiAssistantSheet(),
    );
  }

  @override
  State<PassengerAiAssistantSheet> createState() =>
      _PassengerAiAssistantSheetState();
}

class _PassengerAiAssistantSheetState extends State<PassengerAiAssistantSheet> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final SpeechToText _speech = SpeechToText();
  final List<Map<String, String>> _messages = [
    {
      'sender': 'ai',
      'text':
          'Namaste! Main GoTurant AI hoon. Aap Hindi (हिंदी) ya English dono mein kuchh bhi type ya bol kar poochh sakte hain — Rides, Wallet, PayU, Fares, Date/Time, ya GK!',
    },
  ];
  bool _busy = false;
  bool _listening = false;
  String _replyLang = 'auto'; // 'auto' | 'hi' | 'en'

  @override
  void initState() {
    super.initState();
    final ctrl = context.read<PassengerController>();
    if (ctrl.language == AppLanguage.hi) {
      _replyLang = 'hi';
    }
  }

  @override
  void dispose() {
    _speech.stop();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleMic() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    final ok = await _speech.initialize(
      onStatus: (s) {
        if (!mounted) return;
        if (s == 'done' || s == 'notListening') {
          setState(() => _listening = false);
        }
      },
      onError: (_) {
        if (mounted) setState(() => _listening = false);
      },
    );
    if (!ok || !mounted) return;
    setState(() => _listening = true);
    final locale = _replyLang == 'en' ? 'en_IN' : 'hi_IN';
    await _speech.listen(
      localeId: locale,
      listenFor: const Duration(seconds: 10),
      pauseFor: const Duration(seconds: 2),
      onResult: (res) {
        if (!mounted) return;
        final words = res.recognizedWords.trim();
        if (words.isNotEmpty) {
          _inputCtrl.text = words;
          _inputCtrl.selection =
              TextSelection.fromPosition(TextPosition(offset: words.length));
        }
        if (res.finalResult) {
          setState(() => _listening = false);
        }
      },
    );
  }

  Future<void> _send([String? preset]) async {
    final msg = (preset ?? _inputCtrl.text).trim();
    if (msg.isEmpty || _busy) return;
    if (preset == null) _inputCtrl.clear();

    setState(() {
      _messages.add({'sender': 'user', 'text': msg});
      _busy = true;
    });
    _scrollToBottom();

    final ctrl = context.read<PassengerController>();
    final reply = await ctrl.askAiAssistant(msg, lang: _replyLang);
    if (!mounted) return;

    setState(() {
      _busy = false;
      _messages.add({'sender': 'ai', 'text': reply});
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 140,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.78,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppTheme.primaryYellow,
                child: Icon(Icons.auto_awesome, color: AppTheme.charcoal),
              ),
              title: const Text(
                'GoTurant AI (हिंदी + English)',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
              ),
              subtitle: Text(
                'Wallet ₹${ctrl.profile?.walletBalance ?? 0} • Ask via Text or Mic',
                style: const TextStyle(fontSize: 11.5),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
              child: Row(
                children: [
                  const Text(
                    'Reply Language:',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 8),
                  for (final opt in const [
                    ('auto', 'Auto'),
                    ('hi', 'हिंदी'),
                    ('en', 'English'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          opt.$2,
                          style: const TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800),
                        ),
                        selected: _replyLang == opt.$1,
                        onSelected: (_) => setState(() => _replyLang = opt.$1),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  for (final q in const [
                    'मेरी आज की कितनी राइड्स पूरी हुईं?',
                    'Check Wallet & PayU status',
                    'आज कौन सा दिन और समय है?',
                    'What are fare & parcel rates?',
                    'मेरा नाम और प्रोफ़ाइल बताओ',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        label: Text(q,
                            style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w700)),
                        onPressed: _busy ? null : () => _send(q),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.all(14),
                itemCount: _messages.length,
                itemBuilder: (_, i) {
                  final m = _messages[i];
                  final isAi = m['sender'] == 'ai';
                  return Align(
                    alignment:
                        isAi ? Alignment.centerLeft : Alignment.centerRight,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.80,
                      ),
                      decoration: BoxDecoration(
                        color: isAi
                            ? (ctrl.isDark
                                ? AppTheme.darkCard
                                : const Color(0xFFF3F4F6))
                            : AppTheme.primaryYellow,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        m['text'] ?? '',
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.38,
                          fontWeight: isAi ? FontWeight.w500 : FontWeight.w700,
                          color: isAi
                              ? (ctrl.isDark ? Colors.white : AppTheme.charcoal)
                              : AppTheme.charcoal,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (_listening)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(
                  'Listening... Speak in Hindi or English',
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.dangerRed),
                ),
              ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 14),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'हिंदी या English में कोई भी सवाल पूछें...',
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                        suffixIcon: IconButton(
                          tooltip: 'Speak Hindi/English',
                          icon: Icon(
                            _listening ? Icons.mic : Icons.mic_none,
                            color: _listening
                                ? AppTheme.dangerRed
                                : AppTheme.primaryYellowDark,
                          ),
                          onPressed: _busy ? null : _toggleMic,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: AppTheme.charcoal,
                    child: IconButton(
                      icon: const Icon(Icons.send_rounded,
                          color: AppTheme.primaryYellow, size: 19),
                      onPressed: _busy ? null : () => _send(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
