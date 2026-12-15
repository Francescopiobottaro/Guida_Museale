import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/groq_service.dart';

class OperaChatScreen extends StatefulWidget {
  final Map<String, dynamic> opera;

  const OperaChatScreen({super.key, required this.opera});

  @override
  State<OperaChatScreen> createState() => _OperaChatScreenState();
}

class _OperaChatScreenState extends State<OperaChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  List<dynamic> _messages = [];

  String _linguaSelezionata = 'Italiano';
  bool _isSending = false;
  bool _schedaEspansa = true;

  final List<String> _lingue = [
    'Italiano',
    'English',
    'Français',
    'Español',
    'Deutsch',
  ];

  String get _storageKey {
    final idOpera = widget.opera['id'] ??
        widget.opera['codice_opera'] ??
        widget.opera['titolo'] ??
        'default';
    return 'chat_cronologia_$idOpera';
  }

  Map<String, dynamic> get _messaggioBenvenuto => {
    'sender': 'ai',
    'isWelcome': true,
    'text':
    'Ciao! Sono la guida AI per "${widget.opera['titolo']}". Chiedimi pure qualsiasi curiosità sull\'opera nella tua lingua!',
  };

  @override
  void initState() {
    super.initState();
    _caricaCronologia();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _caricaCronologia() async {
    final prefs = await SharedPreferences.getInstance();
    final savedJson = prefs.getString(_storageKey);

    if (savedJson != null && savedJson.isNotEmpty) {
      try {
        final List<dynamic> decoded = jsonDecode(savedJson);
        if (decoded.isNotEmpty && mounted) {
          setState(() {
            _messages = decoded
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
          });
          _scrollToBottom();
          return;
        }
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _messages = [_messaggioBenvenuto];
      });
    }
  }

  Future<void> _salvaCronologia() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(_messages));
  }

  Future<void> _cancellaCronologia() async {
    final conferma = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancella cronologia'),
        content: const Text(
          'Vuoi cancellare i messaggi di questa chat e iniziare una nuova conversazione?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancella'),
          ),
        ],
      ),
    );

    if (conferma == true) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey);
      if (mounted) {
        setState(() {
          _messages = [_messaggioBenvenuto];
        });
      }
    }
  }

  Future<void> _inviaDomanda() async {
    final testo = _messageController.text.trim();
    if (testo.isEmpty || _isSending) return;

    final cronologiaPrecedente = List<dynamic>.from(_messages);

    setState(() {
      _messages.add({'sender': 'user', 'text': testo});
      _isSending = true;
    });
    _messageController.clear();
    _scrollToBottom();
    await _salvaCronologia();

    try {
      final risposta = await GroqService.rispondiVisitatore(
        opera: widget.opera,
        domanda: testo,
        lingua: _linguaSelezionata,
        cronologia: cronologiaPrecedente,
      );

      if (mounted) {
        setState(() {
          _messages.add({'sender': 'ai', 'text': risposta});
        });
        _scrollToBottom();
        await _salvaCronologia();
      }

      await Supabase.instance.client.from('domande_visitatori').insert({
        'opera_id': widget.opera['id'],
        'titolo_opera': widget.opera['titolo'],
        'domanda': testo,
        'risposta_ai': risposta,
        'lingua': _linguaSelezionata,
        'museo_id': widget.opera['museo_id'],
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _messages.add({
            'sender': 'ai',
            'text': 'Errore di connessione con AI: $e',
          });
        });
        await _salvaCronologia();
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final nomeMuseo = (widget.opera['nome_museo'] ?? '').toString();
    final isPremium = widget.opera['is_premium'] == true;

    return GestureDetector(
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              if (isPremium) ...[
                Icon(
                  Icons.workspace_premium,
                  color: Colors.amber.shade800,
                  size: 20,
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  widget.opera['titolo'] ?? 'Dettaglio Opera',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          actions: [
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _linguaSelezionata,
                icon: const Padding(
                  padding: EdgeInsets.only(right: 4, left: 4),
                  child: Icon(Icons.language),
                ),
                items: _lingue
                    .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _linguaSelezionata = val);
                },
              ),
            ),
            IconButton(
              tooltip: 'Cancella cronologia chat',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: _messages.length > 1 ? _cancellaCronologia : null,
            ),
          ],
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              color: isPremium
                  ? Colors.amber.withValues(alpha: 0.14)
                  : Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .withValues(alpha: 0.5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    onTap: () => setState(() => _schedaEspansa = !_schedaEspansa),
                    title: Text(
                      '${widget.opera['autore']} (${widget.opera['anno']}) • ${widget.opera['sala']}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      '${isPremium ? 'CONTENUTO PREMIUM • ' : ''}${nomeMuseo.isNotEmpty ? '$nomeMuseo • ' : ''}Codice: ${widget.opera['codice_opera']} • Tocca per scheda',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: Icon(
                      _schedaEspansa ? Icons.expand_less : Icons.expand_more,
                    ),
                  ),
                  if (_schedaEspansa)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.opera['scheda_completa'] ??
                                widget.opera['riassunto'] ??
                                '',
                            style: const TextStyle(fontSize: 13.5, height: 1.4),
                          ),
                          if ((widget.opera['dati_grezzi'] ?? '')
                              .toString()
                              .isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Dettagli tecnici: ${widget.opera['dati_grezzi']}',
                              style: TextStyle(
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(14),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final msg = _messages[index];
                  final isUser = msg['sender'] == 'user';
                  return Align(
                    alignment:
                    isUser ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 5),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.78,
                      ),
                      decoration: BoxDecoration(
                        color: isUser
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        msg['text'] ?? '',
                        style: TextStyle(
                          color: isUser ? Colors.white : Colors.black87,
                          fontSize: 14,
                          height: 1.35,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (_isSending)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: LinearProgressIndicator(),
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _messageController,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _inviaDomanda(),
                        decoration: InputDecoration(
                          hintText: 'Fai una domanda in $_linguaSelezionata...',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _isSending ? null : _inviaDomanda,
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}