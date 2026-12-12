import 'package:material_ui/material_ui.dart';

import '../services/updater/github_update_service.dart';
import '../services/updater/update_controller.dart';
import '../theme/design_tokens.dart';
import 'overlays/overlay_library.dart';
import '../services/updater/update_service.dart';

/// Update prompt: version, notes, and the three user decisions.
class UpdateDialog extends StatelessWidget {
  const UpdateDialog({required this.controller, super.key});

  final UpdateController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final info = controller.info;
        final phase = controller.phase;
        final progress = controller.progress;
        final error = controller.error;
        final version = info?.version.toString() ?? '';

        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.all(AppTokens.space5),
          child: OverlaySurface(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OverlayHeader(title: 'Доступна версия $version'),
                const SizedBox(height: AppTokens.space3),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                if (phase == UpdatePhase.downloading) ...[
                  LinearProgressIndicator(value: progress?.fraction),
                  const SizedBox(height: 8),
                  Text(_progressLabel(progress)),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: controller.cancelDownload,
                      child: const Text('Отменить'),
                    ),
                  ),
                ] else if (phase == UpdatePhase.verifying)
                  const Text('Проверяем контрольную сумму…')
                else if (phase == UpdatePhase.installing)
                  const Text('Передаём обновление установщику…')
                else if (error != null) ...[
                  Text(
                    error.userMessage,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                  if (error.message.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      error.message,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ]
                else ...[
                  if (info != null && info.notes.isNotEmpty)
                    Text(info.notes),
                  const SizedBox(height: 12),
                  Text(
                    'Текущая версия: ${controller.currentVersion}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                      ],
                    ),
                  ),
                ),
                OverlayActions(actions: _actions(context, phase)),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _actions(BuildContext context, UpdatePhase phase) {
    if (phase == UpdatePhase.downloading ||
        phase == UpdatePhase.verifying ||
        phase == UpdatePhase.installing) {
      return const <Widget>[];
    }
    if (phase == UpdatePhase.readyToInstall) {
      return [
        TextButton(
          onPressed: () {
            controller.later();
            Navigator.of(context).pop();
          },
          child: const Text('Позже'),
        ),
        FilledButton(
          onPressed: controller.install,
          child: const Text('Установить'),
        ),
      ];
    }
    return [
      TextButton(
        onPressed: () async {
          await controller.skip();
          if (context.mounted) Navigator.of(context).pop();
        },
        child: const Text('Пропустить эту версию'),
      ),
      TextButton(
        onPressed: () {
          controller.later();
          Navigator.of(context).pop();
        },
        child: const Text('Позже'),
      ),
      FilledButton(
        onPressed: controller.downloadAndVerify,
        child: const Text('Обновить сейчас'),
      ),
    ];
  }

  String _progressLabel(DownloadProgress? progress) {
    if (progress == null) return 'Подготовка загрузки…';
    final received = (progress.received / (1024 * 1024)).toStringAsFixed(1);
    final total = progress.total == null
        ? '?'
        : (progress.total! / (1024 * 1024)).toStringAsFixed(1);
    final speed = progress.bytesPerSecond > 0
        ? ' · ${(progress.bytesPerSecond / (1024 * 1024)).toStringAsFixed(1)} МБ/с'
        : '';
    return '$received из $total МБ$speed';
  }
}

/// Settings section for updates, embedded in the app's settings sheet.
class UpdateSettingsTile extends StatelessWidget {
  const UpdateSettingsTile({required this.controller, super.key});

  final UpdateController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            title: const Text('Проверять обновления автоматически'),
            subtitle: const Text('При запуске и далее каждые 6 часов'),
            value: controller.autoCheck,
            onChanged: (value) {
              controller.autoCheck = value;
              controller.restartSchedule();
            },
          ),
          AppSelectField(
            label: 'Канал обновлений',
            icon: Icons.alt_route,
            value: controller.channel == UpdateChannel.beta
                ? UpdateChannel.beta.name
                : UpdateChannel.stable.name,
            options: const [
              OverlayOption(
                value: 'stable',
                label: 'Стабильный — только проверенные версии',
                icon: Icons.verified_outlined,
              ),
              OverlayOption(
                value: 'beta',
                label: 'Бета — новые функции раньше, возможны ошибки',
                icon: Icons.science_outlined,
              ),
            ],
            onChanged: (value) {
              if (value == null) return;
              controller.channel = value == UpdateChannel.beta.name
                  ? UpdateChannel.beta
                  : UpdateChannel.stable;
              controller.restartSchedule();
            },
          ),
          ListTile(
            title: const Text('Текущая версия'),
            subtitle: Text('${controller.currentVersion}'),
            trailing: TextButton(
              onPressed: controller.phase == UpdatePhase.checking
                  ? null
                  : () => controller.check(force: true),
              child: Text(
                controller.phase == UpdatePhase.checking
                    ? 'Проверяем…'
                    : 'Проверить сейчас',
              ),
            ),
          ),
          if (controller.phase == UpdatePhase.upToDate)
            const ListTile(
              leading: Icon(Icons.check_circle_outline),
              title: Text('Установлена последняя версия'),
            ),
          if (controller.error != null)
            ListTile(
              leading: Icon(
                Icons.error_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(controller.error!.userMessage),
            ),
        ],
      ),
    );
  }
}
