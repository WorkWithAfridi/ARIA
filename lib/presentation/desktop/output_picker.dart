part of '../../app/app.dart';

/// Choose where audio goes (desktop). The list comes from the engine, so it
/// follows devices appearing and disappearing while the dialog is open.
Future<void> showOutputPicker(BuildContext context) => showAppDialog<void>(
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
          return AppDialog(
              title: 'Audio output',
              icon: 'speaker-high',
              width: 420,
              scrollable: false,
              bleed: devices.isNotEmpty,
              content: devices.isEmpty
                  ? const Text('Output devices are not available.')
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
                                        ? scheme.onSurface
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
                        ]),
              secondary: DialogAction.close(context, label: 'Close'));
        });
  }
}
