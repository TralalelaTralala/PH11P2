import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_keys.dart';
import '../core/api_kind.dart';

/// API key management + демо-режим + імітація збоїв.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const _modes = {
    MockMode.ok: 'Норма',
    MockMode.serverError: 'Помилка 503',
    MockMode.timeout: 'Таймаут',
    MockMode.rateLimit: 'Ліміт 429',
  };

  Future<void> _editKey(
    BuildContext context,
    ApiKeyStore keys,
    ApiKind k,
  ) async {
    final ctrl = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Ключ ${k.provider}'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'API key',
            helperText: 'Порожнє поле - видалити ключ',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Зберегти'),
          ),
        ],
      ),
    );
    if (v != null) await keys.setKey(k, v);
  }

  @override
  Widget build(BuildContext context) {
    final keys = context.watch<ApiKeyStore>();
    return Scaffold(
      appBar: AppBar(title: const Text('Налаштування')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: SwitchListTile(
              title: const Text('Демо-режим'),
              subtitle: const Text(
                'Відповіді демо-сервера у форматі справжніх API (без ключів)',
              ),
              value: keys.demoMode,
              onChanged: keys.setDemoMode,
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 12, 4, 4),
            child: Text(
              'API-ключі (не зберігаються в коді)',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          for (final k in [ApiKind.weather, ApiKind.news, ApiKind.stocks])
            Card(
              child: ListTile(
                leading: Icon(k.icon, color: k.color),
                title: Text(k.provider),
                subtitle: Text(
                  keys.hasKey(k)
                      ? 'Ключ: ${ApiKeyStore.mask(keys.key(k)!)} · ${keys.isReal(k) ? 'справжній API' : 'демо'}'
                      : 'Ключа немає · демо',
                ),
                trailing: const Icon(Icons.edit),
                onTap: () => _editKey(context, keys, k),
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 12, 4, 4),
            child: Text(
              'Імітація збоїв (демо-сервер)',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          for (final k in [ApiKind.weather, ApiKind.news, ApiKind.stocks])
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  children: [
                    Icon(k.icon, color: k.color),
                    const SizedBox(width: 12),
                    Expanded(child: Text(k.label)),
                    DropdownButton<MockMode>(
                      value: keys.mockModes[k],
                      items: [
                        for (final m in _modes.entries)
                          DropdownMenuItem(value: m.key, child: Text(m.value)),
                      ],
                      onChanged: (m) => keys.setMockMode(k, m!),
                    ),
                  ],
                ),
              ),
            ),
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text(
              'Ключі також можна передати при збірці: flutter run --dart-define-from-file=keys.local.json '
              '(файл у .gitignore, приклад - keys.example.json).',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }
}
