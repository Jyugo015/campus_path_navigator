import 'package:flutter/material.dart';
import '../app_theme.dart';
import '../models/travel_mode.dart';

class TravelModeSelector extends StatelessWidget {
  final TravelMode value;
  final ValueChanged<TravelMode> onChanged;
  const TravelModeSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });
  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppTheme.chipBackground,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedAlign(
                    duration: duration,
                    curve: Curves.easeInOutCubic,
                    alignment: value == TravelMode.walk
                        ? AlignmentDirectional.centerStart
                        : AlignmentDirectional.centerEnd,
                    child: FractionallySizedBox(
                      widthFactor: 0.5,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppTheme.primaryBlue,
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final mode in TravelMode.values)
                      Expanded(
                        child: Semantics(
                          selected: value == mode,
                          inMutuallyExclusiveGroup: true,
                          child: TextButton.icon(
                            onPressed: () {
                              if (value != mode) onChanged(mode);
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: value == mode
                                  ? Colors.white
                                  : AppTheme.textSecondary,
                              minimumSize: const Size(0, 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 12,
                              ),
                              shape: const StadiumBorder(),
                              textStyle: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            icon: Icon(
                              mode == TravelMode.walk
                                  ? Icons.directions_walk_rounded
                                  : Icons.directions_car_rounded,
                              size: 20,
                            ),
                            label: Text(mode.label),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
