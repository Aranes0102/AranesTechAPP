import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../../core/location/routing_service.dart';
import '../../../core/platform/external_nav.dart';
import '../map_state.dart';

class NavigationHud extends StatelessWidget {
  const NavigationHud({
    required this.nav,
    required this.headingDegrees,
    required this.onStop,
    super.key,
  });

  final ActiveNavigation nav;
  final double? headingDegrees;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dest = nav.target.coord;

    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(14),
      color: cs.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            _CompassDial(headingDegrees: headingDegrees ?? 0),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    nav.target.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                  Text(
                    [
                      formatDistance(nav.distanceMeters),
                      formatEta(nav.durationSeconds),
                      if (nav.isOfflineFallback) 'Straight-line (offline)',
                    ].join(' · '),
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onPrimaryContainer.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
            if (dest != null)
              IconButton(
                tooltip: 'Open Google Maps',
                icon: Icon(Icons.open_in_new, color: cs.onPrimaryContainer),
                onPressed: () => openGoogleMapsNavigation(
                  lat: dest.lat,
                  lng: dest.lng,
                  label: nav.target.title,
                ),
              ),
            IconButton(
              tooltip: 'Stop navigation',
              icon: Icon(Icons.close, color: cs.onPrimaryContainer),
              onPressed: onStop,
            ),
          ],
        ),
      ),
    );
  }
}

class _CompassDial extends StatelessWidget {
  const _CompassDial({required this.headingDegrees});

  final double headingDegrees;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(color: Colors.blueGrey.shade300),
      ),
      child: Transform.rotate(
        angle: -headingDegrees * math.pi / 180,
        child: const Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              top: 3,
              child: Text(
                'N',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: Colors.red,
                ),
              ),
            ),
            Icon(Icons.navigation, size: 16, color: Colors.blueAccent),
          ],
        ),
      ),
    );
  }
}
