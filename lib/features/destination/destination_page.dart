import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';

import '../../core/config/app_config.dart';
import '../../core/models/place.dart';
import '../../core/network/api_client.dart';
import '../notifications/notifications_page.dart';

class DestinationPage extends StatelessWidget {
  const DestinationPage({
    super.key,
    this.multiSelect = false,
    this.initialSelectedPlaces = const [],
  });

  final bool multiSelect;
  final List<Place> initialSelectedPlaces;

  @override
  Widget build(BuildContext context) {
    return DestinationBrowserPage(
      scope: 'inside',
      title: 'وجهتك',
      multiSelect: multiSelect,
      initialSelectedPlaces: initialSelectedPlaces,
    );
  }
}

class DestinationBrowserPage extends StatefulWidget {
  const DestinationBrowserPage({
    super.key,
    required this.scope,
    required this.title,
    this.multiSelect = false,
    this.initialSelectedPlaces = const [],
  });

  final String scope;
  final String title;
  final bool multiSelect;
  final List<Place> initialSelectedPlaces;

  @override
  State<DestinationBrowserPage> createState() =>
      _DestinationBrowserPageState();
}

class _DestinationBrowserPageState extends State<DestinationBrowserPage> {
  final ApiClient _apiClient = ApiClient();
  final TextEditingController _searchController = TextEditingController();

  static const LatLng _fayoumCenter = LatLng(29.3084, 30.8428);
  static const LatLng _fayoumOutsideCenter = LatLng(29.3570, 30.6700);

  Timer? _debounce;
  bool _isOpeningMapFromSearch = false;
  bool _isLoading = true;
  String? _errorMessage;
  List<String> _categories = const [];
  List<Place> _searchResults = const [];
  List<Place> _selectedPlaces = const [];

  @override
  void initState() {
    super.initState();
    _selectedPlaces = List<Place>.from(widget.initialSelectedPlaces);
    _loadCategories();
    _loadPlaces();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final response = await _apiClient.get(
        '/places/categories',
        query: {'scope': widget.scope},
      );
      final categories = (response['categories'] as List<dynamic>)
          .map((item) => (item as Map<String, dynamic>)['name'].toString())
          .toList();

      if (!mounted) {
        return;
      }

      setState(() => _categories = categories);
    } on ApiException {
      if (!mounted) {
        return;
      }

      setState(() => _categories = const []);
    }
  }

  Future<void> _loadPlaces({String? category}) async {
    final searchQuery = _searchController.text.trim();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await _apiClient.get(
        '/places',
        query: {
          'scope': widget.scope,
          if (category != null && category.isNotEmpty) 'category': category,
          if (searchQuery.isNotEmpty) 'query': searchQuery,
        },
      );

      final places = (response['places'] as List<dynamic>)
          .map((item) => Place.fromJson(item as Map<String, dynamic>))
          .toList();

      if (!mounted) {
        return;
      }

      setState(() {
        _searchResults = places;
        _isLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _errorMessage = error.message;
        _isLoading = false;
      });
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() {
        _searchResults = const [];
        _isLoading = false;
        _errorMessage = null;
      });
    }
  }

  Future<void> _submitSearch() async {
    final query = _searchController.text.trim();
    if (query.isEmpty || _isOpeningMapFromSearch || !mounted) {
      return;
    }

    FocusScope.of(context).unfocus();
    _isOpeningMapFromSearch = true;
    try {
      await _openMapPicker(initialQuery: query);
    } finally {
      _isOpeningMapFromSearch = false;
    }
  }

  Future<void> _openPlacesForCategory(String category) async {
    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute<dynamic>(
        builder: (_) => _CategoryPlacesPage(
          scope: widget.scope,
          category: category,
          multiSelect: widget.multiSelect,
          initialSelectedPlaces: _selectedPlaces,
        ),
      ),
    );

    if (!mounted || result == null) {
      return;
    }

    if (widget.multiSelect && result is List<Place>) {
      setState(() => _selectedPlaces = List<Place>.from(result));
      return;
    }

    if (result is Place) {
      Navigator.of(context).pop(result);
    }
  }

  Future<void> _openMapPicker({String initialQuery = ''}) async {
    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute<dynamic>(
        builder: (_) => _DestinationMapPickerPage(
          title: widget.title,
          scope: widget.scope,
          initialQuery: initialQuery,
          multiSelect: widget.multiSelect,
          initialSelectedPlaces: _selectedPlaces,
          center:
              widget.scope == 'inside' ? _fayoumCenter : _fayoumOutsideCenter,
        ),
      ),
    );

    if (!mounted || result == null) {
      return;
    }

    if (widget.multiSelect && result is List<Place>) {
      setState(() => _selectedPlaces = List<Place>.from(result));
      return;
    }

    if (result is Place) {
      Navigator.of(context).pop(result);
    }
  }

  void _removeSelectedPlace(Place place) {
    setState(() {
      _selectedPlaces = _selectedPlaces
          .where((item) => item.id != place.id)
          .toList();
    });
  }

  void _confirmMultiSelection() {
    if (_selectedPlaces.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('حددي وجهتين أو أكثر أولًا')),
      );
      return;
    }

    Navigator.of(context).pop(List<Place>.from(_selectedPlaces));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF020202),
      body: SafeArea(
        child: Column(
          children: [
            _DestinationHeader(
              onNotificationsTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const NotificationsPage(),
                  ),
                );
              },
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
                children: [
                  _SearchBar(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    onSubmitted: (_) => _submitSearch(),
                    onSearchTap: _submitSearch,
                  ),
                  const SizedBox(height: 12),
                  const _NearbyBanner(),
                  const SizedBox(height: 14),
                  const Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'تريد الذهاب إلى مكان آخر؟',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _MapLauncherCard(onTap: _openMapPicker),
                  if (widget.multiSelect && _selectedPlaces.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _SelectedPlacesPanel(
                      places: _selectedPlaces,
                      onRemove: _removeSelectedPlace,
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _confirmMultiSelection,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF49D17D),
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: Text(
                          'تأكيد ${_selectedPlaces.length} وجهات',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  if (_errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  if (_isLoading && _searchController.text.trim().isNotEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_searchController.text.trim().isNotEmpty)
                    _SearchResultsList(results: _searchResults)
                  else
                    _CategoryGrid(
                      categories: _categories,
                      onCategoryTap: _openPlacesForCategory,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DestinationHeader extends StatelessWidget {
  const _DestinationHeader({
    required this.onNotificationsTap,
  });

  final VoidCallback onNotificationsTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          _CircleButton(
            icon: Icons.notifications_none_rounded,
            onTap: onNotificationsTap,
          ),
          const Spacer(),
          const Text(
            'مواصلة',
            style: TextStyle(
              color: Color(0xFFFF8A2B),
              fontSize: 24,
              fontWeight: FontWeight.w900,
            ),
          ),
          const Spacer(),
          _CircleButton(
            icon: Icons.arrow_forward_rounded,
            onTap: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.onChanged,
    required this.onSubmitted,
    required this.onSearchTap,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onSearchTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF171717),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF2A2A2A)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 8),
          const Icon(Icons.tune_rounded, color: Color(0xFF787878)),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              textInputAction: TextInputAction.search,
              textAlign: TextAlign.right,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'ابحث عن وجهتك...',
                hintStyle: TextStyle(color: Color(0xFF7A7A7A)),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 16,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: GestureDetector(
              onTap: onSearchTap,
              child: const Icon(
                Icons.search_rounded,
                color: Color(0xFFFF8A2B),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NearbyBanner extends StatelessWidget {
  const _NearbyBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFF8A2B), Color(0xFFE57A1D)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: const Color(0x33FFFFFF),
              borderRadius: BorderRadius.circular(28),
            ),
            child: const Icon(
              Icons.explore_rounded,
              color: Color(0xFF7A4310),
              size: 30,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'اكتشف الأماكن القريبة',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'اعثر على أفضل الخدمات في منطقتك',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: Color(0xFFFCE5D1),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MapLauncherCard extends StatelessWidget {
  const _MapLauncherCard({
    required this.onTap,
  });

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Ink(
          height: 140,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            image: const DecorationImage(
              image: AssetImage('assets/images/map.webp'),
              fit: BoxFit.cover,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x11000000), Color(0xAA000000)],
                  ),
                ),
              ),
              const Center(
                child: Text(
                  'اختار وجهتك من مواصلة',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({
    required this.categories,
    required this.onCategoryTap,
  });

  final List<String> categories;
  final ValueChanged<String> onCategoryTap;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: categories.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.9,
      ),
      itemBuilder: (context, index) {
        final category = categories[index];
        return _CategoryCard(
          title: category,
          icon: _categoryIcon(category),
          onTap: () => onCategoryTap(category),
        );
      },
    );
  }

  static IconData _categoryIcon(String category) {
    switch (category) {
      case 'مقهى':
        return Icons.local_cafe_rounded;
      case 'بوابة':
        return Icons.door_front_door_rounded;
      case 'مدرسة':
        return Icons.school_rounded;
      case 'مطعم':
        return Icons.restaurant_rounded;
      case 'صيدلية':
        return Icons.medical_services_rounded;
      case 'بنك':
        return Icons.account_balance_rounded;
      case 'موقف':
      case 'محطة':
        return Icons.local_gas_station_rounded;
      case 'سوبر ماركت':
      case 'ماركت':
        return Icons.storefront_rounded;
      case 'مدينة':
        return Icons.location_city_rounded;
      default:
        return Icons.place_rounded;
    }
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.title,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Ink(
          decoration: BoxDecoration(
            color: const Color(0xFF181818),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFF262626)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: const Color(0xFFFF8A2B),
                size: 30,
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchResultsList extends StatelessWidget {
  const _SearchResultsList({
    required this.results,
  });

  final List<Place> results;

  @override
  Widget build(BuildContext context) {
    if (results.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Text(
          'لا توجد نتائج حاليا',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: results.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final place = results[index];
        return InkWell(
          onTap: () => Navigator.of(context).pop(place),
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF181818),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFF2A2A2A)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  color: Color(0xFFFF8A2B),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        place.name,
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        place.category,
                        style: const TextStyle(
                          color: Color(0xFF9B9B9B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SelectedPlacesPanel extends StatelessWidget {
  const _SelectedPlacesPanel({
    required this.places,
    required this.onRemove,
  });

  final List<Place> places;
  final ValueChanged<Place> onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF181818),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF2A2A2A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            'الوجهات المختارة (${places.length})',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          ...places.asMap().entries.map((entry) {
            final index = entry.key;
            final place = entry.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => onRemove(place),
                    child: const Icon(
                      Icons.close_rounded,
                      color: Colors.white54,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${index + 1}. ${place.name}',
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _CategoryPlacesPage extends StatefulWidget {
  const _CategoryPlacesPage({
    required this.scope,
    required this.category,
    this.multiSelect = false,
    this.initialSelectedPlaces = const [],
  });

  final String scope;
  final String category;
  final bool multiSelect;
  final List<Place> initialSelectedPlaces;

  @override
  State<_CategoryPlacesPage> createState() => _CategoryPlacesPageState();
}

class _CategoryPlacesPageState extends State<_CategoryPlacesPage> {
  final ApiClient _apiClient = ApiClient();

  bool _isLoading = true;
  String? _errorMessage;
  List<Place> _places = const [];
  List<Place> _selectedPlaces = const [];

  @override
  void initState() {
    super.initState();
    _selectedPlaces = List<Place>.from(widget.initialSelectedPlaces);
    _loadPlaces();
  }

  bool _isSelected(Place place) =>
      _selectedPlaces.any((item) => item.id == place.id);

  void _togglePlace(Place place) {
    final isSelected = _isSelected(place);
    setState(() {
      if (isSelected) {
        _selectedPlaces = _selectedPlaces
            .where((item) => item.id != place.id)
            .toList();
      } else {
        _selectedPlaces = [..._selectedPlaces, place];
      }
    });
  }

  Future<void> _loadPlaces() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await _apiClient.get(
        '/places',
        query: {
          'scope': widget.scope,
          'category': widget.category,
        },
      );

      final places = (response['places'] as List<dynamic>)
          .map((item) => Place.fromJson(item as Map<String, dynamic>))
          .toList();

      if (!mounted) {
        return;
      }

      setState(() {
        _places = places;
        _isLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _errorMessage = error.message;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF020202),
      appBar: AppBar(
        backgroundColor: const Color(0xFF020202),
        surfaceTintColor: Colors.transparent,
        title: Text(widget.category),
        centerTitle: true,
        actions: widget.multiSelect
            ? [
                TextButton(
                  onPressed: _selectedPlaces.isEmpty
                      ? null
                      : () => Navigator.of(context).pop(_selectedPlaces),
                  child: Text(
                    'تأكيد (${_selectedPlaces.length})',
                    style: const TextStyle(
                      color: Color(0xFFFF8A2B),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ]
            : null,
      ),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
                  ? Center(
                      child: Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    )
                  : _places.isEmpty
                      ? const Center(
                          child: Text(
                            'لا توجد أماكن داخل هذا القسم حاليا',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 16,
                            ),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _places.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final place = _places[index];
                            final isSelected = _isSelected(place);
                            return InkWell(
                              onTap: () {
                                if (widget.multiSelect) {
                                  _togglePlace(place);
                                  return;
                                }
                                Navigator.of(context).pop(place);
                              },
                              borderRadius: BorderRadius.circular(18),
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF181818),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: isSelected
                                        ? const Color(0xFFFF8A2B)
                                        : const Color(0xFF2A2A2A),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    if (widget.multiSelect) ...[
                                      Icon(
                                        isSelected
                                            ? Icons.check_circle_rounded
                                            : Icons.radio_button_unchecked_rounded,
                                        color: isSelected
                                            ? const Color(0xFF49D17D)
                                            : const Color(0xFF8A8A8A),
                                      ),
                                      const SizedBox(width: 12),
                                    ],
                                    const Icon(
                                      Icons.location_on_rounded,
                                      color: Color(0xFFFF8A2B),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            place.name,
                                            textAlign: TextAlign.right,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 16,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            place.category,
                                            style: const TextStyle(
                                              color: Color(0xFF9B9B9B),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.icon,
    required this.onTap,
  });

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF171717),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: Colors.white),
        ),
      ),
    );
  }
}

class _DestinationMapPickerPage extends StatefulWidget {
  const _DestinationMapPickerPage({
    required this.title,
    required this.scope,
    required this.center,
    this.initialQuery = '',
    this.multiSelect = false,
    this.initialSelectedPlaces = const [],
  });

  final String title;
  final String scope;
  final LatLng center;
  final String initialQuery;
  final bool multiSelect;
  final List<Place> initialSelectedPlaces;

  @override
  State<_DestinationMapPickerPage> createState() =>
      _DestinationMapPickerPageState();
}

class _DestinationMapPickerPageState extends State<_DestinationMapPickerPage> {
  static const LatLng _fayoumBoundaryCenter = LatLng(29.3084, 30.8428);
  static const double _fayoumCityRadiusKm = 1;
  static const double _outsideServiceExtensionKm = 7;

  final ApiClient _apiClient = ApiClient();
  final MapController _mapController = MapController();
  final TextEditingController _mapSearchController = TextEditingController();
  Timer? _mapSearchDebounce;
  LatLng? _selectedPoint;
  bool _isSearchingMap = false;
  List<Place> _mapSearchResults = const [];
  List<Place> _selectedPlaces = const [];

  @override
  void initState() {
    super.initState();
    _selectedPlaces = List<Place>.from(widget.initialSelectedPlaces);
    if (_selectedPlaces.isNotEmpty) {
      final lastPlace = _selectedPlaces.last;
      _selectedPoint = LatLng(lastPlace.latitude, lastPlace.longitude);
    }
    final initialQuery = widget.initialQuery.trim();
    if (initialQuery.isNotEmpty) {
      _mapSearchController.text = initialQuery;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        _searchMapPlaces(initialQuery);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // لو جاي من الداشبورد بمكان، حدد الماركر تلقائي
    final place = ModalRoute.of(context)?.settings.arguments;
    if (place is Place) {
      _selectedPoint ??= LatLng(place.latitude, place.longitude);
    }
  }

  @override
  void dispose() {
    _mapSearchDebounce?.cancel();
    _mapSearchController.dispose();
    super.dispose();
  }

  bool _isConfirmingSelection = false;

  void _onMapSearchChanged(String value) {
    _mapSearchDebounce?.cancel();
    final query = value.trim();

    if (query.isEmpty) {
      setState(() {
        _isSearchingMap = false;
        _mapSearchResults = const [];
      });
      return;
    }

    _mapSearchDebounce = Timer(
      const Duration(milliseconds: 350),
      () => _searchMapPlaces(query),
    );
  }

  Future<void> _searchMapPlaces(String query) async {
    setState(() => _isSearchingMap = true);

    try {
      final response = await _apiClient.get(
        '',
        baseUrl: AppConfig.mapApiBaseUrl,
        query: {
          'route': 'search',
          'q': query,
        },
      );

      final data = response['data'] as Map<String, dynamic>? ?? const {};
      final results = (data['results'] as List<dynamic>? ?? const [])
          .map(
            (item) => Place.fromMapSearchResult(
              item as Map<String, dynamic>,
              scope: widget.scope,
            ),
          )
          .where(
            (place) => place.latitude != 0 || place.longitude != 0,
          )
          .toList();

      if (!mounted || _mapSearchController.text.trim() != query) {
        return;
      }

      setState(() {
        _mapSearchResults = results;
        _isSearchingMap = false;
      });

      if (results.isNotEmpty) {
        _selectSearchResult(results.first, animateOnly: true);
        return;
      }

      await _searchMapByAddressFallback(query);
    } on ApiException {
      await _searchMapByAddressFallback(query);
    }
  }

  Future<void> _searchMapByAddressFallback(String query) async {
    try {
      final locations = await locationFromAddress('$query، الفيوم، مصر');

      if (!mounted || _mapSearchController.text.trim() != query) {
        return;
      }

      if (locations.isEmpty) {
        setState(() {
          _mapSearchResults = const [];
          _isSearchingMap = false;
        });
        return;
      }

      final fallbackResults = locations
          .map(
            (location) => Place(
              id: Object.hash(query, location.latitude, location.longitude),
              category: widget.scope == 'inside'
                  ? 'خريطة الفيوم'
                  : 'خريطة خارج المدينة',
              name: query,
              scope: widget.scope,
              latitude: location.latitude,
              longitude: location.longitude,
            ),
          )
          .toList();

      setState(() {
        _mapSearchResults = fallbackResults;
        _isSearchingMap = false;
      });

      _selectSearchResult(fallbackResults.first, animateOnly: true);
    } catch (_) {
      if (!mounted || _mapSearchController.text.trim() != query) {
        return;
      }

      setState(() {
        _mapSearchResults = const [];
        _isSearchingMap = false;
      });
    }
  }

  void _selectSearchResult(Place place, {bool animateOnly = false}) {
    final point = LatLng(place.latitude, place.longitude);
    _mapController.move(point, widget.scope == 'inside' ? 15.5 : 13.5);

    setState(() {
      _selectedPoint = point;
      if (!animateOnly) {
        _mapSearchController.text = place.name;
        if (widget.multiSelect) {
          final exists = _selectedPlaces.any((item) => item.id == place.id);
          if (!exists) {
            _selectedPlaces = [..._selectedPlaces, place];
          }
        }
      }
      _mapSearchResults = animateOnly ? _mapSearchResults : const [];
    });
  }

  Place _buildPlaceFromPoint(LatLng point) {
    return Place(
      id: Object.hash(
        point.latitude,
        point.longitude,
        widget.scope,
        _selectedPlaces.length,
      ),
      category:
          widget.scope == 'inside' ? 'خريطة الفيوم' : 'خريطة خارج المدينة',
      name:
          'موقع مختار (${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)})',
      scope: widget.scope,
      latitude: point.latitude,
      longitude: point.longitude,
    );
  }

  void _addPointFromMap(LatLng point) {
    if (!widget.multiSelect) {
      setState(() => _selectedPoint = point);
      return;
    }

    final exists = _selectedPlaces.any(
      (place) =>
          (place.latitude - point.latitude).abs() < 0.00001 &&
          (place.longitude - point.longitude).abs() < 0.00001,
    );

    setState(() {
      _selectedPoint = point;
      if (!exists) {
        _selectedPlaces = [..._selectedPlaces, _buildPlaceFromPoint(point)];
      }
    });
  }

  void _removeMapPlace(Place place) {
    setState(() {
      _selectedPlaces = _selectedPlaces
          .where((item) => item.id != place.id)
          .toList();
      if (_selectedPlaces.isNotEmpty) {
        final lastPlace = _selectedPlaces.last;
        _selectedPoint = LatLng(lastPlace.latitude, lastPlace.longitude);
      } else {
        _selectedPoint = null;
      }
    });
  }

  double _distanceFromFayoumCenterKm(LatLng point) {
    const distance = Distance();
    return distance.as(LengthUnit.Kilometer, _fayoumBoundaryCenter, point);
  }

  bool _isSelectionAllowed(LatLng point) {
    final distanceKm = _distanceFromFayoumCenterKm(point);
    return distanceKm <= _fayoumCityRadiusKm + _outsideServiceExtensionKm;
  }

  Future<bool> _isInsideFayoumCity(LatLng point) async {
    final distanceKm = _distanceFromFayoumCenterKm(point);
    if (distanceKm <= _fayoumCityRadiusKm) {
      return true;
    }

    try {
      final placemarks = await placemarkFromCoordinates(
        point.latitude,
        point.longitude,
      );

      for (final placemark in placemarks) {
        final values = [
          placemark.locality,
          placemark.subLocality,
        ];

        final normalized = values
            .whereType<String>()
            .map((value) => value.trim().toLowerCase())
            .where((value) => value.isNotEmpty)
            .toList();

        if (normalized.any(
          (value) => value.contains('fayoum') || value.contains('الفيوم'),
        )) {
          return true;
        }
      }
    } catch (_) {}

    return false;
  }

  String _validationMessage() {
    if (widget.scope == 'inside') {
      return 'لقد اخترت أن تكون داخل المدينة';
    }

    return 'لا توجد خدمة حاليا في هذه المنطقة';
  }

  Future<void> _confirmSelection() async {
    final point = _selectedPoint;
    if (point == null || _isConfirmingSelection) {
      return;
    }

    setState(() => _isConfirmingSelection = true);

    try {
      final bool isAllowed;
      if (widget.scope == 'inside') {
        isAllowed = await _isInsideFayoumCity(point);
      } else {
        isAllowed = _isSelectionAllowed(point);
      }

      if (!mounted) {
        return;
      }

      if (!isAllowed) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_validationMessage())),
        );
        return;
      }

      if (widget.multiSelect) {
        final exists = _selectedPlaces.any(
          (place) =>
              (place.latitude - point.latitude).abs() < 0.00001 &&
              (place.longitude - point.longitude).abs() < 0.00001,
        );
        final places = exists
            ? _selectedPlaces
            : [..._selectedPlaces, _buildPlaceFromPoint(point)];
        Navigator.of(context).pop(places);
        return;
      }

      Navigator.of(context).pop(_buildPlaceFromPoint(point));
    } finally {
      if (mounted) {
        setState(() => _isConfirmingSelection = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF020202),
      appBar: AppBar(
        backgroundColor: const Color(0xFF020202),
        surfaceTintColor: Colors.transparent,
        title: Text(widget.title),
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: widget.center,
                    initialZoom: widget.scope == 'inside' ? 12.5 : 10.5,
                    onTap: (_, point) {
                      _addPointFromMap(point);
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.example.mowsla',
                    ),
                    if (widget.multiSelect && _selectedPlaces.isNotEmpty)
                      MarkerLayer(
                        markers: _selectedPlaces
                            .map(
                              (place) => Marker(
                                point: LatLng(place.latitude, place.longitude),
                                width: 44,
                                height: 44,
                                child: const Icon(
                                  Icons.location_on_rounded,
                                  color: Color(0xFF49D17D),
                                  size: 38,
                                ),
                              ),
                            )
                            .toList(),
                      )
                    else if (_selectedPoint != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _selectedPoint!,
                            width: 44,
                            height: 44,
                            child: const Icon(
                              Icons.location_on_rounded,
                              color: Color(0xFFFF4D4F),
                              size: 40,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                Positioned(
                  top: 14,
                  right: 14,
                  left: 14,
                  child: Column(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xF2171717),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFF2A2A2A)),
                        ),
                        child: TextField(
                          controller: _mapSearchController,
                          onChanged: _onMapSearchChanged,
                          textAlign: TextAlign.right,
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            hintText: 'ابحثي عن المكان الذي تريدين الذهاب إليه',
                            hintStyle: const TextStyle(
                              color: Color(0xFF7A7A7A),
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 16,
                            ),
                            prefixIcon: _isSearchingMap
                                ? const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Color(0xFFFF8A2B),
                                      ),
                                    ),
                                  )
                                : const Icon(
                                    Icons.search_rounded,
                                    color: Color(0xFFFF8A2B),
                                  ),
                          ),
                        ),
                      ),
                      if (_mapSearchResults.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          constraints: const BoxConstraints(maxHeight: 170),
                          decoration: BoxDecoration(
                            color: const Color(0xF2171717),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF2A2A2A)),
                          ),
                          child: ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            itemCount: _mapSearchResults.length,
                            separatorBuilder: (context, index) => const Divider(
                              height: 1,
                              color: Color(0xFF2A2A2A),
                            ),
                            itemBuilder: (context, index) {
                              final result = _mapSearchResults[index];
                              return ListTile(
                                dense: true,
                                title: Text(
                                  result.name,
                                  textAlign: TextAlign.right,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  '${result.latitude.toStringAsFixed(5)}, ${result.longitude.toStringAsFixed(5)}',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                  ),
                                ),
                                trailing: const Icon(
                                  Icons.location_on_rounded,
                                  color: Color(0xFFFF8A2B),
                                ),
                                onTap: () => _selectSearchResult(result),
                              );
                            },
                          ),
                        ),
                      ],
                      if (widget.multiSelect && _selectedPlaces.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _SelectedPlacesPanel(
                          places: _selectedPlaces,
                          onRemove: _removeMapPlace,
                        ),
                      ],
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xE6141414),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          _selectedPoint == null
                              ? 'اضغطي على الخريطة لاختيار وجهتك'
                              : 'الموقع المختار: ${_selectedPoint!.latitude.toStringAsFixed(5)}, ${_selectedPoint!.longitude.toStringAsFixed(5)}',
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed:
                    ((widget.multiSelect
                                ? _selectedPlaces.isEmpty && _selectedPoint == null
                                : _selectedPoint == null) ||
                            _isConfirmingSelection)
                        ? null
                        : _confirmSelection,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF49D17D),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  _isConfirmingSelection
                      ? 'جارٍ التحقق من الوجهة...'
                      : (widget.multiSelect
                          ? 'تأكيد الوجهات من الخريطة'
                          : 'تأكيد الوجهة من الخريطة'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
