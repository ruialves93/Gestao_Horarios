import 'package:flutter/material.dart';

class MonthCalendarGrid extends StatelessWidget {
  const MonthCalendarGrid({super.key, required this.cells});
  final List<Widget> cells;
  static const weekdays = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
  @override
  Widget build(BuildContext context) => Column(children: [
        SizedBox(
            height: 28,
            child: Row(children: [
              for (final day in weekdays)
                Expanded(
                    child: Center(
                        child: Text(day,
                            key: ValueKey('weekday-$day'),
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                                color: Colors.grey)))),
            ])),
        const SizedBox(height: 2),
        Expanded(
            child: GridView.count(
          padding: EdgeInsets.zero,
          primary: false,
          crossAxisCount: 7,
          childAspectRatio: 0.85,
          physics: const BouncingScrollPhysics(),
          children: [
            for (var index = 0; index < cells.length; index++)
              SizedBox(
                  key: ValueKey('calendar-cell-$index'), child: cells[index])
          ],
        )),
      ]);
}
