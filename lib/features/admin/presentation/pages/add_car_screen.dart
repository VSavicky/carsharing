import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'dart:io';
import 'dart:convert';
import 'package:http/http.dart' as http;

class AddCarScreen extends StatefulWidget {
  final String? carId;
  final Map<String, dynamic>? carData;

  const AddCarScreen({super.key, this.carId, this.carData});

  @override
  State<AddCarScreen> createState() => _AddCarScreenState();
}

class _AddCarScreenState extends State<AddCarScreen> {
  final _plateController = TextEditingController();
  final _coordsController = TextEditingController(text: "55.751244, 37.618423");
  final _priceController = TextEditingController(text: "12");
  final _mileageController = TextEditingController();
  final _fuelController = TextEditingController();
  final _addressController = TextEditingController();
  final _priceRentController = TextEditingController(text: "12");
  final _priceWaitController = TextEditingController(text: "4");
  final _freeBookingController = TextEditingController(text: "20");

  String fuelType = 'Бензин';
  String carStatus = 'available';
  bool childSeat = true;
  String transmission = 'Автомат';
  List<String> selectedMedia = ['Bluetooth'];
  String carType = 'Эконом';
  
  String? selectedBrand;
  String? selectedModel;
  File? _selectedImage;
  final ImagePicker _imagePicker = ImagePicker();
  LatLng? selectedLocation;
  List<List<LatLng>> standardZones = [];

  final Map<String, List<String>> carBrandsAndModels = {
    'Volkswagen': ['Polo', 'Golf', 'Tiguan', 'Passat', 'Touareg'],
    'Toyota': ['Camry', 'Corolla', 'RAV4', 'Land Cruiser', 'Hilux'],
    'BMW': ['3 Series', '5 Series', 'X3', 'X5', '7 Series'],
    'Mercedes': ['C-Class', 'E-Class', 'GLC', 'GLE', 'S-Class'],
    'Audi': ['A4', 'A6', 'Q3', 'Q5', 'Q7'],
    'Kia': ['Rio', 'Cerato', 'Sportage', 'Sorento', 'K5'],
    'Hyundai': ['Solaris', 'Elantra', 'Tucson', 'Santa Fe', 'Sonata'],
    'Skoda': ['Octavia', 'Rapid', 'Kodiaq', 'Superb', 'Fabia'],
    'Renault': ['Logan', 'Duster', 'Megane', 'Kaptur', 'Arkana'],
    'Nissan': ['Qashqai', 'X-Trail', 'Almera', 'Juke', 'Murano'],
    'Changan': ['CS35', 'CS55', 'CS75', 'Uni-K', 'Uni-T'],
    'Haval': ['Jolion', 'F7', 'H6', 'Dargo', 'Dargo X'],
    'Chery': ['Tiggo 4', 'Tiggo 7', 'Tiggo 8', 'Exeed TX', 'Omoda 5'],
    'Omoda': ['Omoda 5', 'Omoda C5', 'Omoda S5'],
    'Zeekr': ['001', '009', 'X', '003'],
    'Tesla': ['Model 3', 'Model Y', 'Model S', 'Model X', 'Cybertruck'],
    'Lamborghini': ['Huracan', 'Aventador', 'Urus', 'Revuelto'],
    'Bugatti': ['Chiron', 'Chiron Sport', 'Chiron Super Sport', 'Divo'],
  };

  void _loadStandardZones() {
    FirebaseFirestore.instance
        .collection('zones')
        .where('type', isEqualTo: 'standard')
        .snapshots()
        .listen((snapshot) {
      List<List<LatLng>> loadedZones = [];
      for (var doc in snapshot.docs) {
        final data = doc.data();
        final coordinates = data['coordinates'] as List<dynamic>?;
        if (coordinates != null && coordinates.isNotEmpty) {
          final points = coordinates.map((coord) {
            final coordMap = coord as Map<String, dynamic>;
            return LatLng(
              coordMap['latitude'] as double,
              coordMap['longitude'] as double,
            );
          }).toList();
          loadedZones.add(points);
        }
      }
      setState(() {
        standardZones = loadedZones;
      });
    });
  }

  bool _isPointInZone(LatLng point, List<LatLng> polygon) {
    int intersectCount = 0;
    for (int i = 0; i < polygon.length; i++) {
      LatLng p1 = polygon[i];
      LatLng p2 = polygon[(i + 1) % polygon.length];

      if ((p1.latitude > point.latitude) != (p2.latitude > point.latitude)) {
        double intersectX = p2.longitude - p1.longitude == 0
            ? p1.longitude
            : (point.latitude - p1.latitude) / (p2.latitude - p1.latitude) * (p2.longitude - p1.longitude) + p1.longitude;
        if (point.longitude < intersectX) {
          intersectCount++;
        }
      }
    }
    return intersectCount % 2 == 1;
  }

  bool _isPointInAnyStandardZone(LatLng point) {
    if (standardZones.isEmpty) return false;
    for (var zone in standardZones) {
      if (_isPointInZone(point, zone)) return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _loadStandardZones();
    if (widget.carData != null) {
      final car = widget.carData!;
      _plateController.text = car['plate_number'] ?? '';
      _coordsController.text = car['coords'] ?? '';
      _mileageController.text = car['mileage']?.toString() ?? '';
      _fuelController.text = car['fuel']?.toString() ?? '';
      _addressController.text = car['address'] ?? '';
      _priceRentController.text = car['price_rent']?.toString() ?? '';
      _priceWaitController.text = car['price_wait']?.toString() ?? '';
      _freeBookingController.text = car['free_time']?.toString() ?? '';
      fuelType = car['fuel_type'] ?? 'Бензин';
      carStatus = car['status'] ?? 'available';
      childSeat = car['features']?['child_seat'] ?? true;
      transmission = car['features']?['transmission'] ?? 'Автомат';
      selectedMedia = List<String>.from(car['features']?['media'] ?? ['Bluetooth']);
      carType = car['car_type'] ?? 'Эконом';
      selectedBrand = car['brand'];
      selectedModel = car['model'];
      
      if (car['coords'] != null) {
        final coords = car['coords'].toString().split(',');
        if (coords.length == 2) {
          final lat = double.tryParse(coords[0].trim());
          final lng = double.tryParse(coords[1].trim());
          if (lat != null && lng != null) {
            selectedLocation = LatLng(lat, lng);
          }
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        title: Text(widget.carId != null ? "Редактировать авто" : "Новое авто", style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
        backgroundColor: Theme.of(context).colorScheme.surface,
        iconTheme: IconThemeData(color: Theme.of(context).colorScheme.primary),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildImageUpload(),
            const SizedBox(height: 24),
            
            _sectionTitle("Основная информация"),
            Row(
              children: [
                Expanded(child: _buildBrandDropdown()),
                const SizedBox(width: 16),
                Expanded(child: _buildModelDropdown()),
              ],
            ),
            const SizedBox(height: 16),
            _buildTextField("Гос. номер", "A 123 AA 799", _plateController),
            
            _buildLabel("Тип машины"),
            _buildChoiceRow(['Эконом', 'Комфорт', 'Бизнес', 'Люкс'], carType, (val) => setState(() => carType = val!)),
            
            _buildLabel("Тип топлива"),
            _buildChoiceRow(['Бензин', 'Электричество', 'Дизель', 'Гибрид'], fuelType, (val) => setState(() => fuelType = val!)),

            const SizedBox(height: 24),
            _sectionTitle("Техническое состояние"),
            _buildLocationPicker(),
            _buildTextField("Пробег (км)", "0", _mileageController),
            _buildTextField("Уровень топлива (%)", "100", _fuelController),
            _buildTextField("Адрес", "ул. Пушкина, 15", _addressController),
            
            _buildLabel("Статус"),
            _buildStatusGrid(),

            const SizedBox(height: 24),
            _sectionTitle("Ценообразование"),
            Row(
              children: [
                Expanded(child: _buildTextField("Стоимость минуты поездки", "12 ₸/мин", _priceRentController)),
                const SizedBox(width: 16),
                Expanded(child: _buildTextField("Стоимость минуты ожидания", "4 ₸/мин", _priceWaitController)),
              ],
            ),
            _buildTextField("Бесплатное бронирование", "Первые 20 минут бесплатно", _freeBookingController),

            const SizedBox(height: 24),
            _sectionTitle("Дополнительные опции"),

            _buildLabel("Детское кресло"),
            _buildToggleRow(['Есть', 'Нет'], childSeat ? 'Есть' : 'Нет', (val) {
              setState(() => childSeat = (val == 'Есть'));
            }),

            _buildLabel("Тип КПП"),
            _buildToggleRow(['Автомат', 'Механика'], transmission, (val) {
              setState(() => transmission = val!);
            }),

            _buildLabel("Bluetooth / CarPlay"),
            _buildMultiSelectRow(['Bluetooth', 'CarPlay', 'Нет']),

            const SizedBox(height: 40),
            _buildAddButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildBrandDropdown() {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Colors.grey.shade300),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: selectedBrand,
        hint: Text("Марка", style: TextStyle(color: Colors.grey.shade600)),
        isExpanded: true,
        items: carBrandsAndModels.keys.map((brand) {
          return DropdownMenuItem(
            value: brand,
            child: Text(brand, style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
          );
        }).toList(),
        onChanged: (value) {
          setState(() {
            selectedBrand = value;
            selectedModel = null;
          });
        },
      ),
    ),
  );
}

Widget _buildModelDropdown() {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Colors.grey.shade300),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: selectedModel,
        hint: Text("Модель", style: TextStyle(color: Colors.grey.shade600)),
        isExpanded: true,
        items: selectedBrand != null
            ? carBrandsAndModels[selectedBrand]!.map((model) {
                return DropdownMenuItem(
                  value: model,
                  child: Text(model, style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
                );
              }).toList()
            : [],
        onChanged: selectedBrand != null
            ? (value) {
                setState(() {
                  selectedModel = value;
                });
              }
            : null,
      ),
    ),
  );
}

Widget _buildImageUpload() {
    return GestureDetector(
      onTap: _pickImage,
      child: Container(
        height: 200,
        width: double.infinity,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: _selectedImage != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.file(
                  _selectedImage!,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                ),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_photo_alternate_outlined, size: 48, color: Colors.grey.shade400),
                  const SizedBox(height: 8),
                  Text("Добавить фото", style: TextStyle(color: Colors.grey.shade600)),
                ],
              ),
      ),
    );
  }

  Future<void> _getAddressFromCoordinates(LatLng point) async {
    try {
      final response = await http.get(
        Uri.parse('https://nominatim.openstreetmap.org/reverse?format=json&lat=${point.latitude}&lon=${point.longitude}&accept-language=ru'),
        headers: {'User-Agent': 'CarSharingApp'},
      );

      print('Response status: ${response.statusCode}');
      print('Response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        String address = data['display_name'] ?? 'Адрес не найден';
        print('Полученный адрес: $address');
        setState(() {
          _addressController.text = address;
        });
      } else {
        print('Ошибка API: статус ${response.statusCode}');
      }
    } catch (e) {
      print('Ошибка получения адреса: $e');
    }
  }

  Widget _buildLocationPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel("Местоположение"),
        Container(
          height: 200,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: FlutterMap(
              options: MapOptions(
                initialCenter: selectedLocation ?? const LatLng(52.937216, 70.203779),
                initialZoom: 13.0,
                onTap: (tapPosition, point) {
                  print('Выбранная точка: ${point.latitude}, ${point.longitude}');
                  print('Загружено зон: ${standardZones.length}');
                  final inZone = _isPointInAnyStandardZone(point);
                  print('В зоне: $inZone');
                  if (!inZone) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("Машина может быть добавлена только в стандартной зоне посадки-высадки"),
                        backgroundColor: Colors.red,
                      ),
                    );
                    return;
                  }
                  setState(() {
                    selectedLocation = point;
                    _coordsController.text = '${point.latitude}, ${point.longitude}';
                  });
                  _getAddressFromCoordinates(point);
                },
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.carsharing',
                ),
                if (standardZones.isNotEmpty)
                  PolygonLayer(
                    polygons: standardZones.map((zone) => Polygon(
                      points: zone,
                      color: Colors.green.withOpacity(0.3),
                      borderColor: Colors.green,
                      borderStrokeWidth: 2,
                    )).toList(),
                  ),
                if (selectedLocation != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: selectedLocation!,
                        width: 40,
                        height: 40,
                        child: const Icon(
                          Icons.location_on,
                          color: Colors.red,
                          size: 40,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        if (selectedLocation != null)
          Padding(
            padding: const EdgeInsets.only(top: 8.0),
            child: Text(
              'Выбрано: ${selectedLocation!.latitude.toStringAsFixed(6)}, ${selectedLocation!.longitude.toStringAsFixed(6)}',
              style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 12),
            ),
          ),
      ],
    );
  }

  Future<void> _pickImage() async {
    final XFile? image = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );
    if (image != null) {
      setState(() {
        _selectedImage = File(image.path);
      });
    }
  }

  Future<String?> _uploadImageToStorage(String carId) async {
    if (_selectedImage == null) return null;
    
    try {
      final storageRef = FirebaseStorage.instance
          .ref()
          .child('cars')
          .child(carId)
          .child('main_photo.jpg');
      
      await storageRef.putFile(_selectedImage!);
      final downloadUrl = await storageRef.getDownloadURL();
      return downloadUrl;
    } catch (e) {
      print('Ошибка загрузки фото: $e');
      return null;
    }
  }

  Widget _buildStatusGrid() {
    return GridView.count(
      shrinkWrap: true,
      crossAxisCount: 2,
      childAspectRatio: 3,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _statusButton("available", "Свободен"),
        _statusButton("rented", "В аренде"),
        _statusButton("maintenance", "В ремонте"),
        _statusButton("low_fuel", "Мало топлива"),
      ],
    );
  }

  Widget _statusButton(String id, String label) {
    bool isSelected = carStatus == id;
    return GestureDetector(
      onTap: () => setState(() => carStatus = id),
      child: Container(
        decoration: BoxDecoration(
          color: isSelected ? Theme.of(context).colorScheme.surface.withOpacity(0.5) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isSelected ? Theme.of(context).colorScheme.primary : Colors.transparent),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.circle, size: 8, color: isSelected ? Theme.of(context).colorScheme.primary : Colors.grey),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(color: isSelected ? Theme.of(context).colorScheme.primary : Colors.black54)),
          ],
        ),
      ),
    );
  }

  Widget _buildAddButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: _saveCarToFirebase,
        style: ElevatedButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.primary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: Text(widget.carId != null ? "Сохранить изменения" : "Добавить автомобиль", style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Future<void> _saveCarToFirebase() async {
    if (selectedBrand == null || selectedModel == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Выберите марку и модель")),
      );
      return;
    }

    if (_plateController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Введите гос. номер")),
      );
      return;
    }

    try {
      DocumentReference docRef;
      
      if (widget.carId != null) {
        // Редактирование существующей машины
        docRef = FirebaseFirestore.instance.collection('cars').doc(widget.carId);
        await docRef.update({
          'brand': selectedBrand,
          'model': selectedModel,
          'plate_number': _plateController.text,
          'status': carStatus,
          'fuel_type': fuelType,
          'car_type': carType,
          'fuel': int.tryParse(_fuelController.text) ?? 100,
          'mileage': int.tryParse(_mileageController.text) ?? 0,
          'coords': _coordsController.text,
          'address': _addressController.text,
          'price': int.tryParse(_priceController.text) ?? 12,
          'price_rent': int.tryParse(_priceRentController.text) ?? 12,
          'price_wait': int.tryParse(_priceWaitController.text) ?? 4,
          'free_time': int.tryParse(_freeBookingController.text) ?? 20,
          'features': {
            'child_seat': childSeat,
            'transmission': transmission,
            'media': selectedMedia,
          },
        });
      } else {
        // Создание новой машины
        docRef = await FirebaseFirestore.instance.collection('cars').add({
          'brand': selectedBrand,
          'model': selectedModel,
          'plate_number': _plateController.text,
          'status': carStatus,
          'fuel_type': fuelType,
          'car_type': carType,
          'fuel': int.tryParse(_fuelController.text) ?? 100,
          'mileage': int.tryParse(_mileageController.text) ?? 0,
          'coords': _coordsController.text,
          'address': _addressController.text,
          'price': int.tryParse(_priceController.text) ?? 12,
          'price_rent': int.tryParse(_priceRentController.text) ?? 12,
          'price_wait': int.tryParse(_priceWaitController.text) ?? 4,
          'free_time': int.tryParse(_freeBookingController.text) ?? 20,
          'features': {
            'child_seat': childSeat,
            'transmission': transmission,
            'media': selectedMedia,
          },
          'image_url': '',
          'created_at': FieldValue.serverTimestamp(),
        });
      }

      final carId = docRef.id;
      
      if (_selectedImage != null) {
        final imageUrl = await _uploadImageToStorage(carId);
        if (imageUrl != null) {
          await docRef.update({'image_url': imageUrl});
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Автомобиль добавлен")),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Ошибка: $e")),
        );
      }
    }
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
  );

  Widget _buildLabel(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(text, style: const TextStyle(color: Colors.grey, fontSize: 14)),
  );

  Widget _buildTextField(String label, String hint, TextEditingController controller) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(label),
        TextField(
          controller: controller,
          decoration: InputDecoration(
            hintText: hint,
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildChoiceRow(List<String> options, String selected, Function(String?) onChanged) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: options.map((option) {
          bool isSelected = selected == option;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(option),
              selected: isSelected,
              selectedColor: Theme.of(context).colorScheme.primary,
              labelStyle: TextStyle(color: isSelected ? Colors.white : Colors.black),
              onSelected: (val) => onChanged(option),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildToggleRow(List<String> options, String current, Function(String?) onTap) {
    return Row(
      children: options.map((opt) {
        bool isSelected = current == opt;
        return Expanded(
          child: GestureDetector(
            onTap: () => onTap(opt),
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              height: 45,
              decoration: BoxDecoration(
                color: isSelected ? Theme.of(context).colorScheme.surface.withOpacity(0.5) : const Color(0xFFF1F3F4),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: Text(opt, style: TextStyle(
                  color: isSelected ? Theme.of(context).colorScheme.primary : Colors.black54,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                )),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildMultiSelectRow(List<String> options) {
    return Row(
      children: options.map((opt) {
        bool isSelected = selectedMedia.contains(opt);
        return Expanded(
          child: GestureDetector(
            onTap: () {
              setState(() {
                if (opt == 'Нет') {
                  selectedMedia = ['Нет'];
                } else {
                  selectedMedia.remove('Нет');
                  isSelected ? selectedMedia.remove(opt) : selectedMedia.add(opt);
                }
              });
            },
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              height: 45,
              decoration: BoxDecoration(
                color: isSelected ? Theme.of(context).colorScheme.surface.withOpacity(0.5) : const Color(0xFFF1F3F4),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(child: Text(opt, style: TextStyle(color: isSelected ? Theme.of(context).colorScheme.primary : Colors.black54))),
            ),
          ),
        );
      }).toList(),
    );
  }
}
