import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'alarm_model.dart';

class AlarmCard extends StatefulWidget {
  final Alarm alarm;
  final VoidCallback onPause;
  final VoidCallback onDelete;

  const AlarmCard({
    super.key,
    required this.alarm,
    required this.onPause,
    required this.onDelete,
  });

  @override
  State<AlarmCard> createState() => _AlarmCardState();
}

class _AlarmCardState extends State<AlarmCard> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _glowAnimation;
  late Animation<double> _shakeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _glowAnimation = Tween<double>(begin: 2.0, end: 12.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInOut,
      ),
    );

    _shakeAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 0.0, end: 0.15), weight: 1),
      TweenSequenceItem(tween: Tween<double>(begin: 0.15, end: -0.15), weight: 2),
      TweenSequenceItem(tween: Tween<double>(begin: -0.15, end: 0.15), weight: 2),
      TweenSequenceItem(tween: Tween<double>(begin: 0.15, end: 0.0), weight: 1),
    ]).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.5, curve: Curves.linear),
      ),
    );

    if (widget.alarm.isTriggered && !widget.alarm.isPaused) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant AlarmCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final isRinging = widget.alarm.isTriggered && !widget.alarm.isPaused;
    final wasRinging = oldWidget.alarm.isTriggered && !oldWidget.alarm.isPaused;
    
    if (isRinging && !wasRinging) {
      _controller.repeat();
    } else if (!isRinging && wasRinging) {
      _controller.stop();
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isRinging = widget.alarm.isTriggered && !widget.alarm.isPaused;
    final isPaused = widget.alarm.isPaused;

    if (isRinging) {
      return AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Container(
            margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                colors: [
                  Colors.red.shade700,
                  Colors.deepOrange.shade600,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.red.withOpacity(0.6),
                  blurRadius: _glowAnimation.value * 1.5,
                  spreadRadius: _glowAnimation.value / 2.0,
                )
              ],
            ),
            child: Card(
              color: Colors.transparent,
              elevation: 0,
              margin: EdgeInsets.zero,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Badge & Bell Icon Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.25),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            '🚨 ALARM TRIGGERED',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        Transform.rotate(
                          angle: _shakeAnimation.value * math.pi,
                          child: const Icon(
                            Icons.notifications_active,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Alarm Title/Info
                    Text(
                      '${widget.alarm.symbol} ${widget.alarm.direction} \$${widget.alarm.target.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.alarm.note.isNotEmpty ? widget.alarm.note : 'No note · ${widget.alarm.soundType}',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withOpacity(0.85),
                      ),
                    ),
                    if (widget.alarm.triggeredAt != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Triggered at: ${widget.alarm.triggeredAt!.toLocal().toString().substring(11, 19)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    const Divider(color: Colors.white24, height: 24),
                    const Text(
                      'Action Required: Silence or Delete the alarm below',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Big buttons side by side
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: Colors.orange.shade800,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            onPressed: widget.onPause,
                            icon: const Icon(Icons.pause),
                            label: const Text(
                              'Pause',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white.withOpacity(0.9),
                              foregroundColor: Colors.red.shade900,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            onPressed: widget.onDelete,
                            icon: const Icon(Icons.delete),
                            label: const Text(
                              'Delete',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
                    )
                  ],
                ),
              ),
            ),
          );
        },
      );
    }

    if (isPaused) {
      return Card(
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        color: Colors.grey.shade100,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(12),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.pause, color: Colors.grey.shade600),
          ),
          title: Text(
            '${widget.alarm.symbol} ${widget.alarm.direction} \$${widget.alarm.target.toStringAsFixed(2)}',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.grey.shade600,
              decoration: TextDecoration.lineThrough,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.alarm.note.isNotEmpty ? widget.alarm.note : 'No note · ${widget.alarm.soundType}',
                style: TextStyle(color: Colors.grey.shade500),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'PAUSED',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey.shade700,
                  ),
                ),
              ),
            ],
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Resume Alarm',
                icon: const Icon(Icons.play_arrow, color: Colors.green),
                onPressed: widget.onPause,
              ),
              IconButton(
                tooltip: 'Delete Alarm',
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: widget.onDelete,
              ),
            ],
          ),
        ),
      );
    }

    // Normal / Monitoring State
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      color: Colors.blue.shade50,
      elevation: 1,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Colors.blue.shade200, width: 1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.blue.shade100,
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.notifications, color: Colors.blue.shade700),
        ),
        title: Text(
          '${widget.alarm.symbol} ${widget.alarm.direction} \$${widget.alarm.target.toStringAsFixed(2)}',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.blue.shade900,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.alarm.note.isNotEmpty ? widget.alarm.note : 'No note · ${widget.alarm.soundType}',
              style: TextStyle(color: Colors.blue.shade700),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.blue.shade200,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                'MONITORING · EVERY ${widget.alarm.frequency}S',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: Colors.blue.shade800,
                ),
              ),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Pause Alarm',
              icon: const Icon(Icons.pause, color: Colors.amber),
              onPressed: widget.onPause,
            ),
            IconButton(
              tooltip: 'Delete Alarm',
              icon: const Icon(Icons.delete, color: Colors.red),
              onPressed: widget.onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
