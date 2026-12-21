part of '../../app/app.dart';

/// Choose where audio goes (desktop). The list comes from the engine, so it
/// follows devices appearing and disappearing while the dialog is open.
Future<void> showOutputPicker(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => const _OutputPickerDialog());

class _OutputPickerDialog extends StatelessWidget {
  const _OutputPickerDialog();

  @override
  Widget build(BuildContext context) {
    final desktop = DesktopController.instance;
    return ListenableBuilder(
        listenable: desktop,
        builder: (context, _) {
          final devices = desktop.devices;
          final scheme = Theme.of(context).colorScheme;
          return AlertDialog(
              title: const Text('Audio output'),
              contentPadding: const EdgeInsets.only(top: 12, bottom: 8),
              content: SizedBox(
                  width: 420,
                  child: devices.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(24),
                          child: Text('Output devices are not available.'))
                      : ListView(shrinkWrap: true, children: [
                          for (final device in devices)
                            ListTile(
                                key: ValueKey('output-${device.id}'),
                                selected: desktop.audioDevice == device.id,
                                leading: PhosphorAssetIcon(
                                    name: desktop.audioDevice == device.id
                                        ? 'check'
                                        : 'speaker-high',
                                    color: desktop.audioDevice == device.id
                                        ? scheme.secondary
                                        : null),
                                title: Text(device.label,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis),
                                onTap: () async {
                                  await desktop.selectAudioDevice(device.id);
                                  if (context.mounted) {
                                    Navigator.of(context).pop();
                                  }
                                }),
                        ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close')),
              ]);
        });
  }
}
