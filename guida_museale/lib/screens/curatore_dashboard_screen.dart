import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/groq_service.dart';

class CuratoreDashboardScreen extends StatefulWidget {
  const CuratoreDashboardScreen({super.key});

  @override
  State<CuratoreDashboardScreen> createState() =>
      _CuratoreDashboardScreenState();
}

class _CuratoreDashboardScreenState extends State<CuratoreDashboardScreen> {
  final _supabase = Supabase.instance.client;

  // Controller Login / Registrazione Museo
  final _nomeMuseoController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isRegisterMode = false;
  bool _isAuthLoading = false;

  // Controller Nuova Opera
  final _codiceController = TextEditingController();
  final _titoloController = TextEditingController();
  final _autoreController = TextEditingController();
  final _annoController = TextEditingController();
  final _salaController = TextEditingController();
  final _datiGrezziController = TextEditingController();
  final _riassuntoController = TextEditingController();
  final _schedaCompletaController = TextEditingController();
  final _prezzoController = TextEditingController(text: '2,99 €');

  bool _isPremiumOpera = false;
  bool _isGenerating = false;
  bool _isSaving = false;
  bool _isLoadingData = false;

  List<dynamic> _mieOpere = [];
  List<dynamic> _domandeMuseo = [];
  String? _loadedForUserId;

  @override
  void dispose() {
    _nomeMuseoController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _codiceController.dispose();
    _titoloController.dispose();
    _autoreController.dispose();
    _annoController.dispose();
    _salaController.dispose();
    _datiGrezziController.dispose();
    _riassuntoController.dispose();
    _schedaCompletaController.dispose();
    _prezzoController.dispose();
    super.dispose();
  }

  Future<void> _autenticaMuseo() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final nomeMuseo = _nomeMuseoController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      _mostraMessaggio('Inserisci email e password.');
      return;
    }
    if (_isRegisterMode && nomeMuseo.isEmpty) {
      _mostraMessaggio('Inserisci il nome del museo per registrarti.');
      return;
    }

    setState(() => _isAuthLoading = true);
    try {
      if (_isRegisterMode) {
        await _supabase.auth.signUp(
          email: email,
          password: password,
          data: {'nome_museo': nomeMuseo},
        );
        _mostraMessaggio('Registrazione completata! Benvenuto, $nomeMuseo.');
      } else {
        await _supabase.auth.signInWithPassword(
          email: email,
          password: password,
        );
      }
      _passwordController.clear();
    } on AuthException catch (e) {
      _mostraMessaggio('Errore accesso: ${e.message}');
    } catch (e) {
      _mostraMessaggio('Errore imprevisto: $e');
    } finally {
      if (mounted) setState(() => _isAuthLoading = false);
    }
  }

  Future<void> _logoutMuseo() async {
    await _supabase.auth.signOut();
    setState(() {
      _mieOpere = [];
      _domandeMuseo = [];
      _loadedForUserId = null;
    });
  }

  Future<void> _caricaDatiMuseo(String userId) async {
    setState(() => _isLoadingData = true);
    try {
      final opereRes = await _supabase
          .from('opere')
          .select()
          .eq('museo_id', userId)
          .order('codice_opera', ascending: true);

      final domandeRes = await _supabase
          .from('domande_visitatori')
          .select()
          .eq('museo_id', userId)
          .order('created_at', ascending: false);

      if (mounted) {
        setState(() {
          _mieOpere = List<dynamic>.from(opereRes);
          _domandeMuseo = List<dynamic>.from(domandeRes);
        });
      }
    } catch (e) {
      _mostraMessaggio('Errore caricamento dati museo: $e');
    } finally {
      if (mounted) setState(() => _isLoadingData = false);
    }
  }

  Future<void> _generaConAI() async {
    if (_titoloController.text.trim().isEmpty ||
        _autoreController.text.trim().isEmpty) {
      _mostraMessaggio('Inserisci almeno Titolo e Autore prima di generare.');
      return;
    }

    setState(() => _isGenerating = true);
    try {
      final res = await GroqService.generaSchedaOpera(
        titolo: _titoloController.text.trim(),
        autore: _autoreController.text.trim(),
        anno: _annoController.text.trim(),
        datiGrezzi: _datiGrezziController.text.trim(),
      );
      setState(() {
        _schedaCompletaController.text = res['scheda_completa'] ?? '';
        _riassuntoController.text = res['riassunto'] ?? '';
      });
      _mostraMessaggio('Scheda e riassunto generati con successo!');
    } catch (e) {
      _mostraMessaggio('Errore generazione AI: $e');
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  Future<void> _salvaOpera(User user) async {
    final codice = _codiceController.text.trim().toUpperCase();
    final titolo = _titoloController.text.trim();

    if (codice.isEmpty || titolo.isEmpty) {
      _mostraMessaggio('Codice Opera e Titolo sono obbligatori.');
      return;
    }

    final nomeMuseo =
    (user.userMetadata?['nome_museo'] ?? user.email ?? 'Museo Partner')
        .toString();

    final prezzoFinale = _prezzoController.text.trim().isEmpty
        ? '2,99 €'
        : _prezzoController.text.trim();

    setState(() => _isSaving = true);
    try {
      await _supabase.from('opere').insert({
        'codice_opera': codice,
        'titolo': titolo,
        'autore': _autoreController.text.trim(),
        'anno': _annoController.text.trim(),
        'sala': _salaController.text.trim(),
        'dati_grezzi': _datiGrezziController.text.trim(),
        'riassunto': _riassuntoController.text.trim(),
        'scheda_completa': _schedaCompletaController.text.trim(),
        'museo_id': user.id,
        'nome_museo': nomeMuseo,
        'is_premium': _isPremiumOpera,
        'prezzo_premium': _isPremiumOpera ? prezzoFinale : null,
      });

      _codiceController.clear();
      _titoloController.clear();
      _autoreController.clear();
      _annoController.clear();
      _salaController.clear();
      _datiGrezziController.clear();
      _riassuntoController.clear();
      _schedaCompletaController.clear();
      setState(() {
        _isPremiumOpera = false;
        _prezzoController.text = '2,99 €';
      });

      _mostraMessaggio('Opera pubblicata nel catalogo del museo!');
      await _caricaDatiMuseo(user.id);
    } catch (e) {
      _mostraMessaggio('Errore salvataggio opera: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _eliminaOpera(dynamic id, String userId) async {
    try {
      await _supabase.from('opere').delete().eq('id', id);
      _mostraMessaggio('Opera rimossa dal catalogo.');
      await _caricaDatiMuseo(userId);
    } catch (e) {
      _mostraMessaggio('Errore eliminazione: $e');
    }
  }

  void _mostraMessaggio(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: _supabase.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final user = _supabase.auth.currentUser;

        if (user == null) {
          return _buildLoginScreen();
        }

        if (_loadedForUserId != user.id) {
          _loadedForUserId = user.id;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _caricaDatiMuseo(user.id);
          });
        }

        return _buildAuthenticatedDashboard(user);
      },
    );
  }

  Widget _buildLoginScreen() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          Icon(
            Icons.account_balance,
            size: 56,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 12),
          Text(
            _isRegisterMode ? 'Registra il tuo Museo' : 'Area Riservata Musei',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            _isRegisterMode
                ? 'Crea un account per catalogare le opere con AI e monitorare i dubbi dei visitatori.'
                : 'Accedi per gestire il catalogo opere e visualizzare gli analytics del tuo museo.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
          ),
          const SizedBox(height: 24),
          if (_isRegisterMode) ...[
            TextField(
              controller: _nomeMuseoController,
              decoration: const InputDecoration(
                labelText: 'Nome del Museo (es. Museo Civico)',
                prefixIcon: Icon(Icons.museum_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
          ],
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email ',
              prefixIcon: Icon(Icons.email_outlined),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _passwordController,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Password (min. 6 caratteri)',
              prefixIcon: Icon(Icons.lock_outline),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _isAuthLoading ? null : _autenticaMuseo,
            icon: _isAuthLoading
                ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
                : Icon(_isRegisterMode ? Icons.app_registration : Icons.login),
            label: Text(
              _isRegisterMode ? 'Crea Account Museo' : 'Accedi alla Dashboard',
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => setState(() => _isRegisterMode = !_isRegisterMode),
            child: Text(
              _isRegisterMode
                  ? 'Hai già un account museo? Accedi'
                  : 'Nuovo museo partner? Registrati ora',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAuthenticatedDashboard(User user) {
    final nomeMuseo =
    (user.userMetadata?['nome_museo'] ?? user.email ?? 'Museo Partner')
        .toString();

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Theme.of(context)
                .colorScheme
                .primaryContainer
                .withValues(alpha: 0.4),
            child: Row(
              children: [
                const Icon(Icons.verified_user, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nomeMuseo,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        user.email ?? '',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Aggiorna dati',
                  icon: const Icon(Icons.refresh, size: 20),
                  onPressed: () => _caricaDatiMuseo(user.id),
                ),
                TextButton.icon(
                  onPressed: _logoutMuseo,
                  icon: const Icon(Icons.logout, size: 18),
                  label: const Text('Esci'),
                ),
              ],
            ),
          ),
          const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.auto_awesome), text: 'Nuova Opera (AI)'),
              Tab(icon: Icon(Icons.analytics_outlined), text: 'Dubbi Frequenti'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildCatalogazioneTab(user),
                _buildAnalyticsTab(user.id),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogazioneTab(User user) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Catalogazione Assistita da AI',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Inserisci i dati essenziali: Groq genererà scheda completa e riassunto divulgativo pronti da revisionare.',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _codiceController,
                  decoration: const InputDecoration(
                    labelText: 'Codice Opera',
                    hintText: 'OP005',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _titoloController,
                  decoration: const InputDecoration(
                    labelText: 'Titolo Opera / Mostra',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _autoreController,
                  decoration: const InputDecoration(
                    labelText: 'Autore',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _annoController,
                  decoration: const InputDecoration(
                    labelText: 'Anno',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _salaController,
            decoration: const InputDecoration(
              labelText: 'Sala espositiva / Percorso (es. Sala 4)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _datiGrezziController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Dati base / Note grezze del curatore',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: _isGenerating ? null : _generaConAI,
            icon: _isGenerating
                ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
                : const Icon(Icons.auto_awesome),
            label: Text(
              _isGenerating
                  ? 'Generazione in corso...'
                  : 'Genera Scheda e Riassunto con AI (Groq)',
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _riassuntoController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Riassunto divulgativo (modificabile)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _schedaCompletaController,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Scheda storico-artistica completa (modificabile)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: _isPremiumOpera
                  ? Colors.amber.withValues(alpha: 0.14)
                  : Colors.grey.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _isPremiumOpera
                    ? Colors.amber.shade700
                    : Colors.grey.shade300,
              ),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  value: _isPremiumOpera,
                  secondary: Icon(
                    Icons.workspace_premium,
                    color: _isPremiumOpera
                        ? Colors.amber.shade800
                        : Colors.grey.shade600,
                  ),
                  title: const Text(
                    'Contenuto Premium (Extra a pagamento)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Attiva per mostre dedicate, percorsi speciali o opere esclusive sbloccabili a pagamento.',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (val) => setState(() => _isPremiumOpera = val),
                ),
                if (_isPremiumOpera)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: TextField(
                      controller: _prezzoController,
                      decoration: const InputDecoration(
                        labelText: 'Prezzo sblocco singolo (es. 2,99 €)',
                        prefixIcon: Icon(Icons.euro),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _isSaving ? null : () => _salvaOpera(user),
            icon: const Icon(Icons.check_circle_outline),
            label: Text(
              _isSaving
                  ? 'Salvataggio...'
                  : 'Approva e Pubblica nel Catalogo',
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: 24),
          const Divider(),
          Text(
            'Le tue opere pubblicate (${_mieOpere.length})',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (_mieOpere.isEmpty)
            Text(
              'Non hai ancora pubblicato opere con questo account museo.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            )
          else
            ..._mieOpere.map((op) {
              final isPremium = op['is_premium'] == true;
              final prezzo = (op['prezzo_premium'] ?? '2,99 €').toString();
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: isPremium ? Colors.amber.shade800 : null,
                    foregroundColor: isPremium ? Colors.white : null,
                    child: Text(
                      (op['codice_opera'] ?? 'OP').toString(),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Row(
                    children: [
                      Expanded(child: Text(op['titolo'] ?? '')),
                      if (isPremium)
                        Container(
                          margin: const EdgeInsets.only(left: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade100,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.amber.shade700),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.workspace_premium,
                                size: 13,
                                color: Colors.amber.shade900,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'PRO • $prezzo',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.amber.shade900,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  subtitle: Text('${op['autore'] ?? ''} • ${op['sala'] ?? ''}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => _eliminaOpera(op['id'], user.id),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildAnalyticsTab(String userId) {
    if (_isLoadingData) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_domandeMuseo.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _caricaDatiMuseo(userId),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 40),
            Icon(Icons.query_stats, size: 54, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            const Text(
              'Nessuna domanda registrata per questo museo',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'Quando i visitatori faranno domande sulle opere pubblicate dal tuo museo, compariranno qui per aiutarti a migliorare i cartellini.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            ),
          ],
        ),
      );
    }

    final conteggioOpere = <String, int>{};
    for (final d in _domandeMuseo) {
      final titolo = (d['titolo_opera'] ?? 'Sconosciuta').toString();
      conteggioOpere[titolo] = (conteggioOpere[titolo] ?? 0) + 1;
    }
    final operaTop = conteggioOpere.entries.reduce(
          (a, b) => a.value >= b.value ? a : b,
    );

    return RefreshIndicator(
      onRefresh: () => _caricaDatiMuseo(userId),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Card(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        Text(
                          '${_domandeMuseo.length}',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Text(
                          'Domande totali',
                          style: TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        Text(
                          operaTop.key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Opera più gettonata (${operaTop.value} domande)',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Ultime domande dei visitatori',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ..._domandeMuseo.map(
                (item) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            item['titolo_opera'] ?? 'Opera',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                        Chip(
                          label: Text(
                            item['lingua'] ?? 'Italiano',
                            style: const TextStyle(fontSize: 11),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Domanda: "${item['domanda'] ?? ''}"',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Risposta AI: ${item['risposta_ai'] ?? ''}',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}