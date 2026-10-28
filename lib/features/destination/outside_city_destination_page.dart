import 'package:flutter/material.dart';

import '../../core/models/place.dart';
import 'destination_page.dart';

class OutsideCityDestinationPage extends StatelessWidget {
  const OutsideCityDestinationPage({
    super.key,
    this.multiSelect = false,
    this.initialSelectedPlaces = const [],
  });

  final bool multiSelect;
  final List<Place> initialSelectedPlaces;

  @override
  Widget build(BuildContext context) {
    return DestinationBrowserPage(
      scope: 'outside',
      title: 'اختيار وجهة خارج المدينة',
      multiSelect: multiSelect,
      initialSelectedPlaces: initialSelectedPlaces,
    );
  }
}
