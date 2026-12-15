import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_keys.dart';

class GroqService {
  static String _currentModel = ApiKeys.groqModel;

  static Future<dynamic> _trovaModelliAttivi() async {
    final res = await http.get(
      Uri.parse('https://api.groq.com/openai/v1/models'),
      headers: {'Authorization': 'Bearer ${ApiKeys.groqApiKey}'},
    );
    if (res.statusCode == 200) {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      final List<dynamic> models = decoded['data'] ?? [];
      final candidati = <String>[];

      for (final m in models) {
        final id = (m['id'] ?? '').toString();
        final lower = id.toLowerCase();
        if (!lower.contains('whisper') &&
            !lower.contains('orpheus') &&
            !lower.contains('tts') &&
            !lower.contains('guard') &&
            !lower.contains('playai')) {
          candidati.add(id);
        }
      }

      candidati.sort((a, b) {
        int score(String s) {
          final l = s.toLowerCase();
          if (l.contains('llama-3.1-8b')) return 0;
          if (l.contains('llama')) return 1;
          if (l.contains('qwen')) return 2;
          if (l.contains('gpt-oss')) return 3;
          if (l.contains('gemma')) return 4;
          return 5;
        }
        return score(a).compareTo(score(b));
      });

      return candidati;
    }
    throw Exception('Impossibile leggere i modelli dal tuo account Groq.');
  }

  static Future<String> _callGroq(
      String systemPrompt,
      String userPrompt, {
        List<dynamic> history = const [],
      }) async {
    final url = Uri.parse('https://api.groq.com/openai/v1/chat/completions');

    final List<dynamic> messagesPayload = [
      {'role': 'system', 'content': systemPrompt},
      ...history,
      {'role': 'user', 'content': userPrompt},
    ];

    Future<http.Response> sendRequest(String modelName) {
      return http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${ApiKeys.groqApiKey}',
        },
        body: jsonEncode({
          'model': modelName,
          'messages': messagesPayload,
          'temperature': 0.3,
        }),
      );
    }

    var response = await sendRequest(_currentModel);

    if (response.statusCode == 404 || response.statusCode == 400) {
      final candidati = await _trovaModelliAttivi();
      for (final modelId in candidati) {
        final attempt = await sendRequest(modelId);
        if (attempt.statusCode == 200) {
          _currentModel = modelId;
          response = attempt;
          break;
        }
      }
    }

    if (response.statusCode == 200) {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      var content = data['choices'][0]['message']['content'].toString().trim();
      content = content.replaceAll(RegExp(r'<think>[\s\S]*?</think>'), '').trim();
      return content;
    } else {
      throw Exception('Errore API Groq (${response.statusCode}): ${response.body}');
    }
  }

  /// 1. Assistente per il Curatore: genera scheda completa e riassunto divulgativo
  static Future<dynamic> generaSchedaOpera({
    required String titolo,
    required String autore,
    required String anno,
    required String datiGrezzi,
  }) async {
    const systemPrompt = '''
Sei un curatore museale esperto. Ricevi i dati essenziali di un'opera d'arte e devi restituire SOLO un oggetto JSON valido con due chiavi esatte:
"scheda_completa": una descrizione storico-artistica chiara, accurata e coinvolgente (circa 80-120 parole), basata esclusivamente sui dati forniti e su fatti storici certi.
"riassunto": un riassunto divulgativo brevissimo di massimo 2 frasi (circa 25-35 parole) adatto a un cartellino digitale.
Non aggiungere markdown, backtick o altro testo fuori dal JSON.
''';

    final userPrompt = '''
Titolo: $titolo
Autore: $autore
Anno: $anno
Note del curatore: $datiGrezzi
''';

    final rawReply = await _callGroq(systemPrompt, userPrompt);
    final cleaned = rawReply.replaceAll('```json', '').replaceAll('```', '').trim();
    final parsed = jsonDecode(cleaned);

    return {
      'scheda_completa': parsed['scheda_completa'] ?? '',
      'riassunto': parsed['riassunto'] ?? '',
    };
  }

  /// 2. Guida Chat adattiva e multilingua con memoria della conversazione
  static Future<String> rispondiVisitatore({
    required Map<String, dynamic> opera,
    required String domanda,
    required String lingua,
    List<dynamic> cronologia = const [],
  }) async {
    final systemPrompt = '''
Sei la guida virtuale del museo. Rispondi al visitatore nella lingua: $lingua.

COME DEVI RISPONDERE:
1. USA PRIMA I DATI DEL MUSEO: Controlla i dati ufficiali dell'opera riportati qui sotto. Se la risposta è già lì, usa quelli.
2. USA LE TUE CONOSCENZE DI STORIA DELL'ARTE: Se il visitatore chiede una curiosità o un dato storico-artistico sull'opera, sull'autore o sulla tecnica (es. tempi di realizzazione, significato dei simboli, storia del dipinto) che NON è scritto nella scheda qui sotto, NON dire che l'informazione non è disponibile: rispondi comunque usando le tue conoscenze storiche verificabili, aggiungendo una breve nota tra parentesi che è un approfondimento storico esterno alla scheda del museo.
3. QUANDO RIFIUTARE: Rifiuta e rimanda al personale di sala SOLO se il visitatore fa domande pratiche sull'edificio del museo (es. orari, biglietti, dove sono i bagni o il bar) oppure domande che non c'entrano nulla con l'arte e l'opera.

Mantieni un tono cordiale, chiaro e coinvolgente (massimo 4-5 frasi).

--- DATI UFFICIALI DELL'OPERA ---
Titolo: ${opera['titolo']}
Autore: ${opera['autore']}
Anno: ${opera['anno']}
Sala: ${opera['sala']}
Riassunto: ${opera['riassunto']}
Scheda Completa: ${opera['scheda_completa']}
Note tecniche: ${opera['dati_grezzi']}
''';

    var messaggiValidi = cronologia
        .where((m) =>
    m is Map &&
        m['isWelcome'] != true &&
        !(m['text'] ?? '').toString().startsWith('Errore di connessione'))
        .toList();

    if (messaggiValidi.length > 10) {
      messaggiValidi = messaggiValidi.sublist(messaggiValidi.length - 10);
    }

    final List<dynamic> historyFormatted = messaggiValidi.map((m) {
      return {
        'role': m['sender'] == 'user' ? 'user' : 'assistant',
        'content': (m['text'] ?? '').toString(),
      };
    }).toList();

    return await _callGroq(
      systemPrompt,
      domanda,
      history: historyFormatted,
    );
  }
}