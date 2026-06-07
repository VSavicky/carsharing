import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class CarFleetScreen extends StatefulWidget {
  const CarFleetScreen({super.key});

  @override
  State<CarFleetScreen> createState() => _CarFleetScreenState();
}

class _CarFleetScreenState extends State<CarFleetScreen> {
  String _selectedFilter = 'Все';
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _allCars = [];
  List<Map<String, dynamic>> _filteredCars = [];

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    _filterCars();
    setState(() {});
  }

  void _filterCars() {
    _filteredCars = _allCars.where((car) {
      final matchesSearch = _searchController.text.isEmpty ||
          (car['plate_number']?.toString().toLowerCase().contains(_searchController.text.toLowerCase()) ?? false) ||
          (car['brand']?.toString().toLowerCase().contains(_searchController.text.toLowerCase()) ?? false) ||
          (car['model']?.toString().toLowerCase().contains(_searchController.text.toLowerCase()) ?? false);

      final matchesFilter = _selectedFilter == 'Все' ||
          (_selectedFilter == 'Свободны' && car['status'] == 'available') ||
          (_selectedFilter == 'В аренде' && car['status'] == 'rented') ||
          (_selectedFilter == 'В ремонте' && (car['status'] == 'in_repair' || car['status'] == 'broken'));

      return matchesSearch && matchesFilter;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          _buildSearchAndFilters(),
          Expanded(child: _buildCarList()),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Автопарк", style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.bold)),
          Text("Управление автомобилями", style: TextStyle(color: Colors.grey, fontSize: 12)),
        ],
      ),
      backgroundColor: Theme.of(context).colorScheme.surface,
      elevation: 0,
      actions: [
        IconButton(onPressed: () {}, icon: Icon(Icons.map_outlined, color: Theme.of(context).colorScheme.primary)),
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: CircleAvatar(
            backgroundColor: Theme.of(context).colorScheme.surface.withOpacity(0.5),
            child: IconButton(
              onPressed: () => _showAddCarDialog(),
              icon: Icon(Icons.add, color: Theme.of(context).colorScheme.primary),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchAndFilters() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: "Поиск по номеру или модели",
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surface,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['Все', 'Свободны', 'В аренде', 'В ремонте'].map((filter) {
                bool isSelected = _selectedFilter == filter;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filter),
                    selected: isSelected,
                    selectedColor: Theme.of(context).colorScheme.primary,
                    labelStyle: TextStyle(color: isSelected ? Colors.white : Colors.black),
                    onSelected: (val) {
              _selectedFilter = filter;
              _filterCars();
              setState(() {});
            },
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCarList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('cars').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        
        final cars = snapshot.data!.docs;
        _allCars = cars.map((doc) {
          final car = doc.data() as Map<String, dynamic>;
          car['id'] = doc.id;
          return car;
        }).toList();
        
        final filtered = _allCars.where((car) {
          final matchesSearch = _searchController.text.isEmpty ||
              (car['plate_number']?.toString().toLowerCase().contains(_searchController.text.toLowerCase()) ?? false) ||
              (car['brand']?.toString().toLowerCase().contains(_searchController.text.toLowerCase()) ?? false) ||
              (car['model']?.toString().toLowerCase().contains(_searchController.text.toLowerCase()) ?? false);

          final matchesFilter = _selectedFilter == 'Все' ||
              (_selectedFilter == 'Свободны' && car['status'] == 'available') ||
              (_selectedFilter == 'В аренде' && car['status'] == 'rented') ||
              (_selectedFilter == 'В ремонте' && (car['status'] == 'in_repair' || car['status'] == 'broken'));

          return matchesSearch && matchesFilter;
        }).toList();

        _filteredCars = filtered;

        if (_filteredCars.isEmpty) {
          return Center(
            child: Text(
              'Машины не найдены',
              style: TextStyle(color: Colors.grey, fontSize: 16),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _filteredCars.length,
          itemBuilder: (context, index) {
            return _buildCarCard(_filteredCars[index]);
          },
        );
      },
    );
  }

  Widget _buildCarCard(Map<String, dynamic> car) {
    return GestureDetector(
      onTap: () {
        Navigator.pushNamed(
          context,
          '/cardetail',
          arguments: {
            'carId': car['id'] ?? '',
            'carData': car,
          },
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)],
        ),
      child: Column(
        children: [
          Stack(
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                child: Image.network(car['image_url'] ?? '', height: 180, width: double.infinity, fit: BoxFit.cover, errorBuilder: (context, error, stackTrace) {
                  return Container(
                    height: 180,
                    width: double.infinity,
                    color: Colors.grey[300],
                    child: const Icon(Icons.directions_car, size: 50, color: Colors.grey),
                  );
                }),
              ),
              Positioned(
                top: 12, left: 12,
                child: _buildStatusBadge(car['status'] ?? 'available'),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text("${car['brand'] ?? ''} ${car['model'] ?? ''}", 
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    _buildPlateNumber(car['plate_number'] ?? ''),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined, size: 14, color: Colors.grey),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        car['address'] ?? "ул. Пушкина, 15",
                        style: const TextStyle(color: Colors.grey),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _carInfoItem(Icons.local_gas_station_outlined, "${car['fuel'] ?? 0}%"),
                    _carInfoItem(Icons.speed_outlined, "${car['mileage'] ?? 0} км"),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color color; String text;
    switch(status) {
      case 'available': color = Colors.green; text = "Свободен"; break;
      case 'rented': color = Colors.blue; text = "В аренде"; break;
      case 'broken': color = Colors.red; text = "Неисправна"; break;
      case 'in_repair': color = Colors.orange; text = "В ремонте"; break;
      default: color = Colors.grey; text = status;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
      child: Row(
        children: [
          Icon(Icons.check_circle_outline, color: color, size: 14),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildPlateNumber(String number) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(6)),
      child: Text(number, style: const TextStyle(fontWeight: FontWeight.bold)),
    );
  }

  Widget _carInfoItem(IconData icon, String value) {
    return Row(
      children: [
        Icon(icon, size: 16, color: Colors.grey),
        const SizedBox(width: 4),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    );
  }

  void _showAddCarDialog() {
    Navigator.pushNamed(context, '/addcar');
  }
}
