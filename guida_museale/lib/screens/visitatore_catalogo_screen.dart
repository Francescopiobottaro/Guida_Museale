import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'opera_chat_screen.dart';

class VisitatoreCatalogoScreen extends StatefulWidget {
  const VisitatoreCatalogoScreen({super.key});

  @override
  State<VisitatoreCatalogoScreen> createState() =>
      _VisitatoreCatalogoScreenState();
}

class _VisitatoreCatalogoScreenState extends State<VisitatoreCatalogoScreen> {
  final _codiceController = TextEditingController();
  List<dynamic> _tutteLeOpere = [];
  List<String> _museiDisponibili = [];
  List<String> _opereSbloccate = [];
  List<String> _museiPassSbloccati = [];
  String? _museoSelezionato;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _caricaSblocchi();
    _caricaOpere();
  }

  @override
  void dispose() {
    _codiceController.dispose();
    super.dispose();
  }

  Future<void> _caricaSblocchi() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _opereSbloccate =
            prefs.getStringList('premium_opere_sbloccate') ?? [];
        _museiPassSbloccati =
            prefs.getStringList('premium_musei_sbloccati') ?? [];
      });
    }
  }

  Future<void> _azzeraSblocchiDemo() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('premium_opere_sbloccate');
    await prefs.remove('premium_musei_sbloccati');
    if (mounted) {
      setState(() {
        _opereSbloccate = [];
        _museiPassSbloccati = [];
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Acquisti demo azzerati: contenuti Premium bloccati.'),
        ),
      );
    }
  }

  String _estraiNomeMuseo(dynamic opera) {
    final raw = (opera['nome_museo'] ?? '').toString().trim();
    return raw.isEmpty ? 'Museo Partner' : raw;
  }

  String _idUnivocoOpera(dynamic opera) {
    return (opera['id'] ?? opera['codice_opera'] ?? opera['titolo'] ?? '')
        .toString();
  }

  bool _isOperaSbloccata(dynamic opera) {
    if (opera['is_premium'] != true) return true;
    final museo = _estraiNomeMuseo(opera);
    if (_museiPassSbloccati.contains(museo)) return true;
    return _opereSbloccate.contains(_idUnivocoOpera(opera));
  }

  Future<void> _caricaOpere() async {
    setState(() => _isLoading = true);
    try {
      final response = await Supabase.instance.client
          .from('opere')
          .select()
          .order('codice_opera', ascending: true);

      final listaOpere = List<dynamic>.from(response);
      final setMusei = <String>{};
      for (final op in listaOpere) {
        setMusei.add(_estraiNomeMuseo(op));
      }
      final listaMusei = setMusei.toList()..sort();

      if (mounted) {
        setState(() {
          _tutteLeOpere = listaOpere;
          _museiDisponibili = listaMusei;
          if (_museoSelezionato != null &&
              !_museiDisponibili.contains(_museoSelezionato)) {
            _museoSelezionato = null;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Errore caricamento catalogo: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<dynamic> get _opereDelMuseoSelezionato {
    if (_museoSelezionato == null) return [];
    return _tutteLeOpere
        .where((op) => _estraiNomeMuseo(op) == _museoSelezionato)
        .toList();
  }

  void _apriDaCodice() {
    final codice = _codiceController.text.trim().toUpperCase();
    if (codice.isEmpty) return;

    final trovata = _opereDelMuseoSelezionato.where(
          (op) => (op['codice_opera'] ?? '').toString().toUpperCase() == codice,
    );

    if (trovata.isNotEmpty) {
      FocusManager.instance.primaryFocus?.unfocus();
      _codiceController.clear();
      _gestisciAperturaOpera(trovata.first);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Nessuna opera trovata con codice "$codice" in questo museo.',
          ),
        ),
      );
    }
  }

  void _gestisciAperturaOpera(dynamic opera) {
    if (_isOperaSbloccata(opera)) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OperaChatScreen(opera: Map<String, dynamic>.from(opera)),
        ),
      );
    } else {
      _mostraPaywallPremium(opera);
    }
  }

  Future<void> _confermaAcquisto({
    required dynamic opera,
    required bool interoMuseo,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    if (interoMuseo) {
      final museo = _estraiNomeMuseo(opera);
      final aggiornati = List<String>.from(_museiPassSbloccati);
      if (!aggiornati.contains(museo)) aggiornati.add(museo);
      await prefs.setStringList('premium_musei_sbloccati', aggiornati);
      if (mounted) setState(() => _museiPassSbloccati = aggiornati);
    } else {
      final idOp = _idUnivocoOpera(opera);
      final aggiornati = List<String>.from(_opereSbloccate);
      if (!aggiornati.contains(idOp)) aggiornati.add(idOp);
      await prefs.setStringList('premium_opere_sbloccate', aggiornati);
      if (mounted) setState(() => _opereSbloccate = aggiornati);
    }

    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: Colors.amber.shade900,
        content: Text(
          interoMuseo
              ? 'Pass Completo sbloccato! Accesso illimitato a tutte le mostre extra.'
              : 'Contenuto Premium "${opera['titolo']}" sbloccato!',
        ),
      ),
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OperaChatScreen(opera: Map<String, dynamic>.from(opera)),
      ),
    );
  }

  void _mostraPaywallPremium(dynamic opera) {
    final prezzoSingolo = (opera['prezzo_premium'] ?? '2,99 €').toString();
    final nomeMuseo = _estraiNomeMuseo(opera);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: CircleAvatar(
                  radius: 28,
                  backgroundColor: Colors.amber.shade100,
                  child: Icon(
                    Icons.workspace_premium,
                    size: 32,
                    color: Colors.amber.shade900,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Contenuto Extra Premium',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: Colors.amber.shade900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                opera['titolo'] ?? 'Opera Esclusiva',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Questa opera fa parte dei percorsi e delle mostre speciali di $nomeMuseo. Sblocca l\'accesso per avviare la chat AI dedicata in 5 lingue.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  color: Colors.grey.shade700,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => _confermaAcquisto(
                  opera: opera,
                  interoMuseo: false,
                ),
                icon: const Icon(Icons.lock_open),
                label: Text('Sblocca questo contenuto • $prezzoSingolo'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.amber.shade800,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => _confermaAcquisto(
                  opera: opera,
                  interoMuseo: true,
                ),
                icon: const Icon(Icons.workspace_premium_outlined),
                label: const Text('Pass Completo Museo (Tutto incluso) • 4,99 €'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: () => _confermaAcquisto(
                  opera: opera,
                  interoMuseo: true,
                ),
                icon: const Icon(Icons.school_outlined, size: 18),
                label: const Text('Tariffa Studenti (Pass Completo -50%) • 2,49 €'),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final opereFiltrate = _opereDelMuseoSelezionato;
    final hasSblocchi =
        _opereSbloccate.isNotEmpty || _museiPassSbloccati.isNotEmpty;

    return RefreshIndicator(
      onRefresh: _caricaOpere,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 1,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.account_balance,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Dove ti trovi oggi?',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (hasSblocchi)
                        TextButton(
                          onPressed: _azzeraSblocchiDemo,
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(0, 30),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'Reset PRO',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Seleziona il museo dal menu a tendina per visualizzare le opere esposte e i percorsi extra.',
                    style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _museoSelezionato,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.museum_outlined),
                      hintText: 'Scegli un museo...',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 14,
                      ),
                    ),
                    items: _museiDisponibili
                        .map(
                          (museo) => DropdownMenuItem<String>(
                        value: museo,
                        child: Text(
                          museo,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                        .toList(),
                    onChanged: (val) {
                      FocusManager.instance.primaryFocus?.unfocus();
                      setState(() {
                        _museoSelezionato = val;
                        _codiceController.clear();
                      });
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (_isLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_museoSelezionato == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
              child: Column(
                children: [
                  Icon(
                    Icons.touch_app_outlined,
                    size: 52,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _museiDisponibili.isEmpty
                        ? 'Nessun museo disponibile al momento.'
                        : 'Apri il box qui sopra e seleziona un museo per iniziare la visita.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            )
          else ...[
              Card(
                color: Theme.of(context)
                    .colorScheme
                    .primaryContainer
                    .withValues(alpha: 0.45),
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Cerca per Codice Opera',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Inserisci il codice indicato accanto al cartellino (es. OP101, OP201) oppure seleziona un\'opera dalla lista.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.grey.shade800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _codiceController,
                              textCapitalization: TextCapitalization.characters,
                              onSubmitted: (_) => _apriDaCodice(),
                              decoration: const InputDecoration(
                                prefixIcon: Icon(Icons.tag),
                                hintText: 'Es. OP101',
                                filled: true,
                                fillColor: Colors.white,
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          FilledButton.icon(
                            onPressed: _apriDaCodice,
                            icon: const Icon(Icons.arrow_forward),
                            label: const Text('Apri'),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Opere e Percorsi • $_museoSelezionato',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              if (opereFiltrate.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Nessuna opera pubblicata per questo museo.',
                    textAlign: TextAlign.center,
                  ),
                )
              else
                ...opereFiltrate.map((opera) {
                  final isPremium = opera['is_premium'] == true;
                  final sbloccata = _isOperaSbloccata(opera);
                  final prezzo = (opera['prezzo_premium'] ?? '2,99 €').toString();

                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    shape: isPremium
                        ? RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: Colors.amber.shade700,
                        width: 1.4,
                      ),
                    )
                        : null,
                    color: isPremium
                        ? Colors.amber.withValues(alpha: 0.06)
                        : null,
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(14),
                      leading: CircleAvatar(
                        radius: 24,
                        backgroundColor: isPremium
                            ? Colors.amber.shade800
                            : Theme.of(context).colorScheme.primary,
                        child: Text(
                          (opera['codice_opera'] ?? 'OP').toString(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      title: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isPremium)
                            Container(
                              margin: const EdgeInsets.only(bottom: 5),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: sbloccata
                                    ? Colors.green.shade100
                                    : Colors.amber.shade100,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    sbloccata
                                        ? Icons.verified
                                        : Icons.workspace_premium,
                                    size: 13,
                                    color: sbloccata
                                        ? Colors.green.shade900
                                        : Colors.amber.shade900,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    sbloccata
                                        ? 'PREMIUM SBLOCCATO'
                                        : 'PREMIUM • $prezzo',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: sbloccata
                                          ? Colors.green.shade900
                                          : Colors.amber.shade900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          Text(
                            opera['titolo'] ?? '',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text(
                            '${opera['autore'] ?? ''} (${opera['anno'] ?? ''}) • ${opera['sala'] ?? ''}',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            opera['riassunto'] ?? '',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ],
                      ),
                      trailing: Icon(
                        sbloccata ? Icons.chat_bubble_outline : Icons.lock,
                        color: isPremium && !sbloccata
                            ? Colors.amber.shade800
                            : null,
                      ),
                      onTap: () => _gestisciAperturaOpera(opera),
                    ),
                  );
                }),
            ],
        ],
      ),
    );
  }
}