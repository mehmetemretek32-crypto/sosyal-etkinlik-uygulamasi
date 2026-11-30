import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/user_model.dart';
import '../../services/notification_service.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'map_picker_screen.dart';

class CreateEventScreen extends StatefulWidget {
  final UserModel currentUser;
  final VoidCallback onSuccess;

  const CreateEventScreen({super.key, required this.currentUser, required this.onSuccess});

  @override
  State<CreateEventScreen> createState() => _CreateEventScreenState();
}

class _CreateEventScreenState extends State<CreateEventScreen> {
  final _formKey = GlobalKey<FormState>();
  final Color _primaryColor = const Color(0xFF6A1221); // İMZA BORDO
  bool _isLoading = false;

  final TextEditingController _titleController = TextEditingController();

  String _selectedCategory = 'Eğlence';
  final List<String> _categories = ['Eğlence', 'Spor', 'Eğitim', 'Oyun', 'Sohbet', 'Yemek', 'Kültür', 'Müzik'];

  final TextEditingController _tagController = TextEditingController();
  final List<String> _tags = [];

  bool _isOnline = false;
  final TextEditingController _locationController = TextEditingController();
  LatLng? _selectedLatLng;
  final TextEditingController _platformController = TextEditingController();
  final TextEditingController _platformLinkController = TextEditingController();

  DateTime? _startDate; TimeOfDay? _startTime;
  DateTime? _endDate; TimeOfDay? _endTime;

  bool _hasCapacityLimit = true;
  final TextEditingController _capacityController = TextEditingController(text: '10');
  bool _requiresApproval = true;

  String _selectedCover = 'https://images.unsplash.com/photo-1511671782779-c97d3d27a1d4?auto=format&fit=crop&w=800&q=80';

  final Map<String, List<String>> _categoryCovers = {
    'Eğlence': [
      'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?auto=format&fit=crop&w=800&q=80',
      'https://images.unsplash.com/photo-1492684223066-81342ee5ff30?auto=format&fit=crop&w=800&q=80',
    ],
    'Spor': [
      'https://images.unsplash.com/photo-1461896836934-ffe607ba8211?auto=format&fit=crop&w=800&q=80',
      'https://images.unsplash.com/photo-1517649763962-0c623266ddc0?auto=format&fit=crop&w=800&q=80',
    ],
    'Eğitim': [
      'https://images.unsplash.com/photo-1523240795612-9a054b0db644?auto=format&fit=crop&w=800&q=80',
      'https://images.unsplash.com/photo-1434030216411-0b793f4b4173?auto=format&fit=crop&w=800&q=80',
    ],
    'Oyun': [
      'https://images.unsplash.com/photo-1511512578047-dfb367046420?auto=format&fit=crop&w=800&q=80',
      'https://images.unsplash.com/photo-1538481199705-c710c4e965fc?auto=format&fit=crop&w=800&q=80',
    ],
    'Sohbet': [
      'https://images.unsplash.com/photo-1543269865-cbf427effbad?auto=format&fit=crop&w=800&q=80',
      'https://images.unsplash.com/photo-1529156069898-49953e39b3ac?auto=format&fit=crop&w=800&q=80',
    ],
    'Yemek': [
      'https://images.unsplash.com/photo-1555396273-367ea4eb4db5?auto=format&fit=crop&w=800&q=80',
      'https://images.unsplash.com/photo-1517248135467-4c7edcad34c4?auto=format&fit=crop&w=800&q=80',
    ],
    'Kültür': [
      'https://images.unsplash.com/photo-1460723237483-7a6dc9d0b212?auto=format&fit=crop&w=800&q=80',
      'https://images.unsplash.com/photo-1518998053901-5348d3961a04?auto=format&fit=crop&w=800&q=80',
    ],
    'Müzik': [
      'https://images.unsplash.com/photo-1511671782779-c97d3d27a1d4?auto=format&fit=crop&w=800&q=80',
      'https://images.unsplash.com/photo-1470225620780-dba8ba36b745?auto=format&fit=crop&w=800&q=80',
    ],
  };

  @override
  void initState() {
    super.initState();
    _selectedCover = _categoryCovers[_selectedCategory]!.first;
  }

  void _onCategoryChanged(String category) {
    setState(() {
      _selectedCategory = category;
      _selectedCover = _categoryCovers[category]!.first;
    });
  }

  void _addTag() {
    final text = _tagController.text.trim();
    if (text.isNotEmpty && !_tags.contains(text)) {
      setState(() { _tags.add(text); _tagController.clear(); });
    }
  }

  Future<void> _pickDate(bool isStart) async {
    final picked = await showDatePicker(
      context: context, initialDate: DateTime.now(), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (context, child) => Theme(data: Theme.of(context).copyWith(colorScheme: ColorScheme.light(primary: _primaryColor)), child: child!),
    );
    if (picked != null) setState(() { isStart ? _startDate = picked : _endDate = picked; });
  }

  Future<void> _pickTime(bool isStart) async {
    final picked = await showTimePicker(
      context: context, initialTime: TimeOfDay.now(),
      builder: (context, child) => Theme(data: Theme.of(context).copyWith(colorScheme: ColorScheme.light(primary: _primaryColor)), child: child!),
    );
    if (picked != null) setState(() { isStart ? _startTime = picked : _endTime = picked; });
  }

  Future<void> _saveEvent() async {
    if (!_formKey.currentState!.validate()) return;
    if (_startDate == null || _startTime == null || _endDate == null || _endTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tarih/saat eksik.')));
      return;
    }
    setState(() => _isLoading = true);
    try {
      final start = DateTime(_startDate!.year, _startDate!.month, _startDate!.day, _startTime!.hour, _startTime!.minute);
      final end = DateTime(_endDate!.year, _endDate!.month, _endDate!.day, _endTime!.hour, _endTime!.minute);
      final title = _titleController.text.trim();
      final locationName = _isOnline ? _platformController.text.trim() : _locationController.text.trim();

      final docRef = await FirebaseFirestore.instance.collection('events').add({
        'hostId': widget.currentUser.uid,
        'hostName': widget.currentUser.fullName,
        'title': title,
        'category': _selectedCategory,
        'coverImage': _selectedCover,
        'tags': _tags,
        'isOnline': _isOnline,
        'locationName': locationName,
        'platformLink': _isOnline ? _platformLinkController.text.trim() : '',
        'latitude': _isOnline ? null : _selectedLatLng?.latitude,
        'longitude': _isOnline ? null : _selectedLatLng?.longitude,
        'eventDate': Timestamp.fromDate(start),
        'endDate': Timestamp.fromDate(end),
        'maxCapacity': _hasCapacityLimit ? int.tryParse(_capacityController.text) ?? 10 : 999,
        'requiresApproval': _requiresApproval,
        'currentCount': 1,
        'approvedUserIds': [widget.currentUser.uid],
        'pendingUserIds': [],
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 1. Oluşturan kişiye bildirim
      const String myTitle = 'Etkinliğin Yayında! 🚀';
      final String myBody = '"$title" etkinliğin başarıyla oluşturuldu ve keşfette yayınlandı.';

      final myNotifRef = await FirebaseFirestore.instance.collection('notifications').add({
        'toUserId': widget.currentUser.uid,
        'title': myTitle,
        'message': myBody,
        'body': myBody,
        'eventId': docRef.id,
        'type': 'event_created',
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });

      await NotificationService().showLocalNotification(
        title: myTitle,
        body: myBody,
        payloadData: {
          'notificationId': myNotifRef.id,
          'type': 'event_created',
          'eventId': docRef.id,
        },
      );

      // 2. Diğer kullanıcılara bildirim
      _broadcastNewEventToUsers(docRef.id, title, locationName);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Etkinlik oluşturuldu!', style: TextStyle(color: Colors.white)), backgroundColor: Colors.black),
        );
        widget.onSuccess();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Hata: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _broadcastNewEventToUsers(String eventId, String eventTitle, String location) async {
    try {
      final usersSnapshot = await FirebaseFirestore.instance.collection('users').get();
      final batch = FirebaseFirestore.instance.batch();

      final notifTitle = 'Yeni Etkinlik Keşfet! 📍';
      final notifBody = location.isNotEmpty
          ? 'Yakınında yeni bir etkinlik oluşturuldu: "$eventTitle" ($location). Hemen incele!'
          : 'Yeni bir etkinlik oluşturuldu: "$eventTitle". Hemen incele!';

      for (var userDoc in usersSnapshot.docs) {
        if (userDoc.id == widget.currentUser.uid) continue;

        final notifRef = FirebaseFirestore.instance.collection('notifications').doc();
        batch.set(notifRef, {
          'toUserId': userDoc.id,
          'title': notifTitle,
          'message': notifBody,
          'body': notifBody,
          'eventId': eventId,
          'type': 'new_nearby_event',
          'isRead': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      await batch.commit();
    } catch (_) {}
  }

  InputDecoration _customInputDeco(String hint, bool isDark) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
      filled: true,
      fillColor: isDark ? const Color(0xFF1E1E1E) : Colors.grey.shade50,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: Colors.grey.shade200)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: isDark ? Colors.transparent : Colors.grey.shade200)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: _primaryColor, width: 2)),
    );
  }

  Widget _buildStep(int number, String title, Widget content, {bool isLast = false}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 32, height: 32,
              decoration: BoxDecoration(color: _primaryColor, shape: BoxShape.circle),
              child: Center(child: Text('$number', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
            ),
            if (!isLast) Container(width: 2, height: 160, color: isDark ? Colors.grey.shade800 : Colors.grey.shade200),
          ],
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: textColor)),
              const SizedBox(height: 12),
              content,
              const SizedBox(height: 32),
            ],
          ),
        )
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
      appBar: AppBar(
        title: Text('Yeni Etkinlik', style: TextStyle(fontWeight: FontWeight.w900, color: textColor)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(icon: Icon(Icons.close_rounded, color: textColor), onPressed: () => Navigator.pop(context)),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: _primaryColor))
          : Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              _buildStep(1, 'Başlık', TextFormField(
                controller: _titleController,
                style: TextStyle(color: textColor, fontWeight: FontWeight.bold),
                decoration: _customInputDeco('Etkinlik Başlığı', isDark),
                validator: (v) => v!.isEmpty ? 'Gerekli' : null,
              )),

              _buildStep(2, 'Kategori', SizedBox(
                height: 40,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: _categories.length,
                  itemBuilder: (context, index) {
                    final cat = _categories[index];
                    final isSel = cat == _selectedCategory;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(cat),
                        selected: isSel,
                        onSelected: (v) => _onCategoryChanged(cat),
                        selectedColor: _primaryColor,
                        labelStyle: TextStyle(color: isSel ? Colors.white : textColor, fontWeight: FontWeight.bold),
                      ),
                    );
                  },
                ),
              )),

              // KAPAK FOTOĞRAFI BÖLÜMÜ
              _buildStep(3, 'Kapak Fotoğrafı', Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.network(
                      _selectedCover,
                      height: 160,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        height: 160,
                        color: _primaryColor.withOpacity(0.1),
                        child: Center(child: Icon(Icons.image_outlined, color: _primaryColor, size: 40)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 56,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: _categoryCovers[_selectedCategory]!.length,
                      itemBuilder: (context, index) {
                        final img = _categoryCovers[_selectedCategory]![index];
                        final isChosen = img == _selectedCover;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedCover = img),
                          child: Container(
                            margin: const EdgeInsets.only(right: 10),
                            decoration: BoxDecoration(
                              border: Border.all(color: isChosen ? _primaryColor : Colors.transparent, width: 2.5),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                img,
                                width: 70,
                                height: 56,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(width: 70, height: 56, color: Colors.grey.shade300),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  )
                ],
              )),

              _buildStep(4, 'Konum', Column(
                children: [
                  Row(children: [
                    Expanded(child: ChoiceChip(label: const Center(child: Text('Fiziksel')), selected: !_isOnline, onSelected: (v) => setState(() => _isOnline = false))),
                    const SizedBox(width: 8),
                    Expanded(child: ChoiceChip(label: const Center(child: Text('Online')), selected: _isOnline, onSelected: (v) => setState(() => _isOnline = true))),
                  ]),
                  const SizedBox(height: 12),
                  if (!_isOnline) TextFormField(
                    controller: _locationController,
                    style: TextStyle(color: textColor, fontWeight: FontWeight.w600),
                    decoration: _customInputDeco('Mekan Adı (Ör: Kafe)', isDark).copyWith(
                        suffixIcon: IconButton(icon: const Icon(Icons.map_rounded), onPressed: () async {
                          final LatLng? loc = await Navigator.push(context, MaterialPageRoute(builder: (_) => const MapPickerScreen()));
                          if (loc != null) setState(() => _selectedLatLng = loc);
                        })
                    ), validator: (v) => v!.isEmpty ? 'Gerekli' : null,
                  ) else ...[
                    TextFormField(controller: _platformController, style: TextStyle(color: textColor, fontWeight: FontWeight.w600), decoration: _customInputDeco('Platform (Ör: Zoom)', isDark).copyWith(prefixIcon: Icon(Icons.computer, color: Colors.grey.shade400)), validator: (v) => v!.isEmpty ? 'Gerekli' : null),
                    const SizedBox(height: 12),
                    TextFormField(controller: _platformLinkController, style: TextStyle(color: textColor, fontWeight: FontWeight.w600), decoration: _customInputDeco('Link (İsteğe Bağlı)', isDark).copyWith(prefixIcon: Icon(Icons.link, color: Colors.grey.shade400))),
                  ]
                ],
              )),

              _buildStep(5, 'Takvim', Column(
                children: [
                  Row(children: [
                    Expanded(child: InkWell(onTap: () => _pickDate(true), child: Container(padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12), decoration: BoxDecoration(color: isDark ? const Color(0xFF1E1E1E) : Colors.grey.shade50, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade200)), child: Text(_startDate == null ? 'Başlama Tarihi' : DateFormat('dd MMM', 'tr').format(_startDate!), style: TextStyle(fontWeight: FontWeight.w600, color: _startDate == null ? Colors.grey.shade400 : textColor))))),
                    const SizedBox(width: 12),
                    Expanded(child: InkWell(onTap: () => _pickTime(true), child: Container(padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12), decoration: BoxDecoration(color: isDark ? const Color(0xFF1E1E1E) : Colors.grey.shade50, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade200)), child: Text(_startTime == null ? 'Saat' : _startTime!.format(context), style: TextStyle(fontWeight: FontWeight.w600, color: _startTime == null ? Colors.grey.shade400 : textColor))))),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: InkWell(onTap: () => _pickDate(false), child: Container(padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12), decoration: BoxDecoration(color: isDark ? const Color(0xFF1E1E1E) : Colors.grey.shade50, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade200)), child: Text(_endDate == null ? 'Bitiş Tarihi' : DateFormat('dd MMM', 'tr').format(_endDate!), style: TextStyle(fontWeight: FontWeight.w600, color: _endDate == null ? Colors.grey.shade400 : textColor))))),
                    const SizedBox(width: 12),
                    Expanded(child: InkWell(onTap: () => _pickTime(false), child: Container(padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12), decoration: BoxDecoration(color: isDark ? const Color(0xFF1E1E1E) : Colors.grey.shade50, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade200)), child: Text(_endTime == null ? 'Saat' : _endTime!.format(context), style: TextStyle(fontWeight: FontWeight.w600, color: _endTime == null ? Colors.grey.shade400 : textColor))))),
                  ]),
                ],
              )),

              _buildStep(6, 'Ayarlar', Column(
                children: [
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Kapasite Limiti', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)), Switch(value: _hasCapacityLimit, activeColor: _primaryColor, onChanged: (v) => setState(() => _hasCapacityLimit = v))]),
                  if (_hasCapacityLimit) Padding(padding: const EdgeInsets.only(top: 8), child: TextFormField(controller: _capacityController, style: TextStyle(color: textColor, fontWeight: FontWeight.w600), keyboardType: TextInputType.number, decoration: _customInputDeco('Kişi Sayısı', isDark), validator: (v) => v!.isEmpty ? 'Girin' : null)),
                  const SizedBox(height: 16),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Katılım Onayı', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)), Switch(value: _requiresApproval, activeColor: _primaryColor, onChanged: (v) => setState(() => _requiresApproval = v))]),
                ],
              ), isLast: true),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saveEvent,
                  style: ElevatedButton.styleFrom(backgroundColor: _primaryColor, padding: const EdgeInsets.symmetric(vertical: 20), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
                  child: const Text('KAYDET', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
