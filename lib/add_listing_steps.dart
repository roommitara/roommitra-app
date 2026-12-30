part of 'add_listing_screen.dart';

// फॉर्म के हिस्से: 3 ज़रूरी (फोटो, किराया, लोकेशन) + वैकल्पिक जानकारी।
// यह फ़ाइल add_listing_screen.dart का हिस्सा है।
extension _AddListingSteps on _AddListingScreenState {
  // ------------------------------------------------------------ छोटे विजेट

  Widget _choice(String text, bool sel, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: sel ? AppColors.primary : AppColors.tint,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: sel ? Colors.white : AppColors.primary,
            ),
          ),
        ),
      ),
    );
  }

  String _titleHint() {
    switch (_category) {
      case 'shop':
        return t('जैसे - मेन बाज़ार में दुकान', 'e.g. Shop in main market');
      case 'pg_hostel':
        return t('जैसे - लड़कों के लिए PG (खाना सहित)',
            'e.g. PG for boys (food included)');
      case 'sharing':
        return t('जैसे - 2BHK में रूम पार्टनर चाहिए',
            'e.g. Room partner needed in 2BHK');
      case 'flat':
        return t('जैसे - 2BHK फ्लैट (फर्निश्ड)', 'e.g. 2BHK Flat (Furnished)');
      default:
        return t('जैसे - 1BHK रूम (फर्निश्ड)', 'e.g. 1BHK Room (Furnished)');
    }
  }

  // ------------------------------------------------------------ पूरा फॉर्म

  Widget _body() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _waLink(),
        _headerCard(
            Icons.bolt,
            t('30 सेकंड में लिस्टिंग', '30-second listing'),
            t('कमरे का प्रकार चुनें, फिर फोटो, किराया, लोकेशन और अपना मोबाइल नंबर डालें। बाकी सब वैकल्पिक है।',
                'Choose the room type, then add a photo, the rent, the location and your mobile number. Everything else is optional.')),
        _typeCard(),
        _photosCard(),
        _rentCard(),
        _locationCard(),
        _facilitiesCard(),
        _phoneCard(),
        _optionalTile(),
      ],
    );
  }

  // ------------------------------------------------------------ कमरे का प्रकार (ज़रूरी)

  /// सबसे ऊपर: कमरा किस प्रकार का है (सिंगल, डबल, फ्लैट, दुकान...)।
  /// यही Search/Filter में काम आता है, इसलिए चुनना ज़रूरी है (पहले से कुछ चुना हुआ नहीं)।
  Widget _typeCard() {
    final missing = _showErrors && _category.isEmpty;
    final isSharing = _category == 'sharing';
    final isGB = _category == 'girls_boys';
    return _card(
      error: missing,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(t('कमरे का प्रकार', 'Room type'), required: true),
          Text(
            t('सही प्रकार चुनें, ताकि Search और Filter में आपका कमरा सही लोगों को दिखे।',
                'Pick the right type so your listing shows up correctly in Search and Filter.'),
            style: TextStyle(fontSize: 11.5, color: AppColors.muted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: listingCategories.map((c) {
              final sel = c.code == _category;
              return GestureDetector(
                onTap: () => _set(() => _category = c.code),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: sel ? AppColors.primary : AppColors.tint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(c.icon,
                          size: 20,
                          color: sel ? Colors.white : AppColors.primary),
                      const SizedBox(width: 6),
                      Text(
                        c.label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: sel ? Colors.white : AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          if (missing)
            _errText(t('कमरे का प्रकार चुनें', 'Choose the room type')),
          if (isSharing || isGB) ...[
            const SizedBox(height: 14),
            _label(isSharing
                ? t('रूम पार्टनर कौन चाहिए?', 'Who do you want as room partner?')
                : t('किनके लिए?', 'For whom?')),
            Row(
              children: [
                _choice(isSharing ? t('लड़का', 'Male') : t('लड़के', 'Boys'),
                    _gender == 'male', () => _set(() => _gender = 'male')),
                const SizedBox(width: 10),
                _choice(
                    isSharing ? t('लड़की', 'Female') : t('लड़कियाँ', 'Girls'),
                    _gender == 'female',
                    () => _set(() => _gender = 'female')),
              ],
            ),
          ],
          const SizedBox(height: 12),
          _dropdown<int>(
            t('कमरों की संख्या', 'Number of rooms'),
            _rooms,
            [1, 2, 3, 4, 5]
                .map((n) => DropdownMenuItem<int>(
                    value: n, child: Text(n == 5 ? '5+' : '$n')))
                .toList(),
            (v) {
              if (v != null) _set(() => _rooms = v);
            },
          ),
        ],
      ),
    );
  }

  /// "Form nahi bharna? WhatsApp par bhejo"
  Widget _waLink() {
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        onPressed: _openWhatsapp,
        icon: const Icon(Icons.chat, size: 18),
        label: Text(t('फॉर्म नहीं भरना? WhatsApp पर भेजें',
            'Form nahi bharna? WhatsApp par bhejo')),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ 1. फोटो

  Widget _photoTile(int i, double w) {
    final photoLabels = _photoLabels;
    final label = i < photoLabels.length
        ? '${i + 1}. ${photoLabels[i]}'
        : t('फोटो ${i + 1}', 'Photo ${i + 1}');
    return SizedBox(
      width: w,
      height: w * 0.85,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.file(File(_photos[i].path), fit: BoxFit.cover),
            Positioned(
              top: 4,
              right: 4,
              child: GestureDetector(
                onTap: () => _set(() => _photos.removeAt(i)),
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: const BoxDecoration(
                    color: Color(0xCC000000),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close, size: 16, color: Colors.white),
                ),
              ),
            ),
            Positioned(
              left: 4,
              right: 4,
              bottom: 4,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0x99000000),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pickBtn(IconData icon, String text, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 74,
          decoration: BoxDecoration(
            color: AppColors.tintLight,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.primary, width: 1.2),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: AppColors.primary, size: 28),
              const SizedBox(height: 4),
              Text(text,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _photosCard() {
    final missing = _showErrors && _photos.length < _minPhotos;
    return _card(
      error: missing,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(t('1. कमरे की फोटो', '1. Room photos'), required: true),
          Row(
            children: [
              _pickBtn(Icons.photo_camera, t('कैमरा से लें', 'Take with camera'),
                  () => _pick(ImageSource.camera)),
              const SizedBox(width: 10),
              _pickBtn(Icons.photo_library,
                  t('गैलरी से चुनें', 'Choose from gallery'),
                  () => _pick(ImageSource.gallery)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            t('कम से कम $_minPhotos फोटो ज़रूरी। JPG, PNG (अधिकतम 5MB प्रति फोटो)',
                'At least $_minPhotos photo required. JPG, PNG (maximum 5MB per photo)'),
            style: TextStyle(fontSize: 11.5, color: AppColors.muted),
          ),
          if (_photos.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    t('चुनी गई फोटो (${_photos.length}/$_maxPhotos)',
                        'Selected photos (${_photos.length}/$_maxPhotos)'),
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text),
                  ),
                ),
                GestureDetector(
                  onTap: () => _set(() => _photos.clear()),
                  child: Row(
                    children: [
                      Text(t('सभी हटाएं', 'Remove all'),
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.danger)),
                      const SizedBox(width: 4),
                      Icon(Icons.delete_outline,
                          size: 18, color: AppColors.danger),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, c) {
                const gap = 8.0;
                final w = (c.maxWidth - gap * 2) / 3;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children:
                      List.generate(_photos.length, (i) => _photoTile(i, w)),
                );
              },
            ),
          ],
          if (missing)
            _errText(t('कम से कम $_minPhotos फोटो जोड़ना ज़रूरी है',
                'Please add at least $_minPhotos photo')),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ 2. किराया

  Widget _rentCard() {
    final rent = int.tryParse(_rent.text.trim()) ?? 0;
    return _card(
      _field(t('2. किराया (₹ प्रति माह)', '2. Rent (Kiraya ₹ per month)'),
          _rent,
          hint: t('जैसे - 5000', 'e.g. 5000'),
          required: true,
          icon: Icons.currency_rupee,
          keyboard: TextInputType.number,
          maxLength: 6,
          digitsOnly: true,
          error: _showErrors && rent <= 0
              ? t('किराया लिखें (0 से ज़्यादा)', 'Enter the rent (more than 0)')
              : null),
    );
  }

  // ------------------------------------------------------------ 3. लोकेशन

  Widget _locationCard() {
    final loc = _loc;
    final missing = _showErrors && loc == null;
    return _card(
      error: missing,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(t('3. बिल्डिंग की लोकेशन', '3. Building location'),
              required: true),
          if (loc == null) ...[
            SizedBox(
              width: double.infinity,
              height: 58,
              child: ElevatedButton.icon(
                onPressed: _locBusy ? null : _useGps,
                icon: _locBusy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.5, color: Colors.white),
                      )
                    : const Icon(Icons.my_location, size: 24),
                label: Text(
                  _locBusy
                      ? t('लोकेशन ढूँढ रहे हैं...', 'Finding location...')
                      : t('मेरी बिल्डिंग की लोकेशन सेट करो',
                          'Meri Building ki Location Set Karo'),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AppColors.primary,
                  disabledForegroundColor: Colors.white70,
                  textStyle: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
            Center(
              child: TextButton(
                onPressed: _locBusy ? null : _pickLocation,
                child: Text(
                  t('मैप पर एडजस्ट करें', 'Map pe adjust karein'),
                  style: TextStyle(
                      fontSize: 13,
                      decoration: TextDecoration.underline,
                      color: AppColors.primary),
                ),
              ),
            ),
            if (missing)
              _errText(t('लोकेशन सेट करना ज़रूरी है',
                  'Setting the location is required')),
          ] else ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.tintLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.check_circle,
                          color: AppColors.primary, size: 24),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          t('लोकेशन सेट हो गई', 'Location is set'),
                          style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.text),
                        ),
                      ),
                    ],
                  ),
                  if (loc.address.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      loc.address,
                      style: TextStyle(
                          fontSize: 13, height: 1.4, color: AppColors.text),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    '${loc.lat.toStringAsFixed(5)}, ${loc.lng.toStringAsFixed(5)}',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                TextButton(
                  onPressed: _locBusy ? null : _pickLocation,
                  child: Text(
                    t('मैप पर एडजस्ट करें', 'Map pe adjust karein'),
                    style: TextStyle(
                        fontSize: 13,
                        decoration: TextDecoration.underline,
                        color: AppColors.primary),
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _locBusy ? null : _useGps,
                  icon: _locBusy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location, size: 16),
                  label: Text(t('GPS दोबारा लें', 'Use GPS again')),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    textStyle: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------ सुविधाएँ (टिक करें)

  /// "Room ke saath kya milega? (Tick karein)": सब वैकल्पिक, टाइप कुछ नहीं करना।
  /// चुने हुए id _amen में जाते हैं, जो पहले की तरह amenities कॉलम में सेव होते हैं।
  Widget _facilitiesCard() {
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(t('कमरे के साथ क्या मिलेगा? (टिक करें)',
              'Room ke saath kya milega? (Tick karein)')),
          Text(
            t('सिर्फ वही चुनें जो आपके कमरे में है। कुछ भी लिखना नहीं है।',
                'Pick only what your room has. No typing needed.'),
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: facilityOptions.map((a) {
              final on = _amen.contains(a.id);
              return FilterChip(
                avatar: Icon(a.icon,
                    size: 18, color: on ? Colors.white : AppColors.primary),
                label: Text(a.label),
                selected: on,
                selectedColor: AppColors.primary,
                backgroundColor: AppColors.tint,
                checkmarkColor: Colors.white,
                labelStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: on ? Colors.white : AppColors.primary,
                ),
                side: BorderSide(
                    color: on ? AppColors.primary : AppColors.border),
                onSelected: (v) => _set(() {
                  if (v) {
                    _amen.add(a.id);
                  } else {
                    _amen.remove(a.id);
                  }
                }),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ मालिक का मोबाइल नंबर (ज़रूरी)

  Widget _phoneCard() {
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _field(t('4. आपका मोबाइल नंबर', '4. Your mobile number'), _phone,
              hint: t('10 अंकों का नंबर', '10-digit number'),
              required: true,
              icon: Icons.phone,
              keyboard: TextInputType.phone,
              maxLength: 10,
              digitsOnly: true,
              error: _showErrors && !_phoneOk
                  ? t('सही 10 अंकों का मोबाइल नंबर लिखें',
                      'Enter a valid 10-digit mobile number')
                  : null),
          Text(
            t('किरायेदार इसी नंबर पर कॉल / WhatsApp करेंगे। ये नंबर सबको नहीं दिखता, सिर्फ कॉल या WhatsApp के बटन से ही संपर्क होता है।',
                'Tenants will call / WhatsApp this number. It is not shown to everyone, only the call or WhatsApp buttons use it.'),
            style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ बाकी सब (वैकल्पिक)

  Widget _optionalTile() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          controller: _optCtrl,
          initiallyExpanded: false,
          maintainState: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          iconColor: AppColors.primary,
          collapsedIconColor: AppColors.primary,
          shape: const Border(),
          collapsedShape: const Border(),
          title: Text(
            t('अधिक जानकारी (वैकल्पिक) — Wi-Fi, पार्किंग, एरिया आदि',
                'More Details (Optional) — Wi-Fi, Parking, Area, etc.'),
            style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: AppColors.text),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              t('नाम, WhatsApp नंबर, पता, पार्किंग आदि',
                  'Name, WhatsApp number, address, parking, etc.'),
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ),
          children: _optionalFields(),
        ),
      ),
    );
  }

  List<Widget> _optionalFields() {
    return [
      // शीर्षक
      _field(t('लिस्टिंग का शीर्षक', 'Title / Heading'), _title,
          hint: _titleHint(), icon: Icons.title, maxLength: 60),

      // शहर और इलाका
      _dropdown<String>(
        t('शहर चुनें', 'City'),
        _city,
        allCities
            .map((c) =>
                DropdownMenuItem<String>(value: c, child: Text(cityName(c))))
            .toList(),
        (v) {
          if (v != null && v != _city) {
            _set(() {
              _city = v;
              _area.clear();
            });
          }
        },
      ),
      _label(t('इलाका/एरिया', 'Area/Locality')),
      TextField(
        controller: _area,
        readOnly: true,
        onTap: () async {
          final a = await showAreaPicker(context, _city);
          if (a != null) _set(() => _area.text = a);
        },
        style: TextStyle(fontSize: 15, color: AppColors.text),
        decoration: _deco(t('इलाका चुनने के लिए दबाएँ', 'Tap to choose area'),
            icon: Icons.location_city),
      ),
      const SizedBox(height: 10),
      // डिपॉजिट, क्षेत्रफल, मंज़िल
      _field(t('सिक्योरिटी डिपॉजिट / एडवांस (₹)', 'Deposit / Advance (₹)'),
          _deposit,
          hint: t('जैसे - 10000', 'e.g. 10000'),
          icon: Icons.savings_outlined,
          keyboard: TextInputType.number,
          maxLength: 7,
          digitsOnly: true),
      _field(t('एरिया (sq ft)', 'Area (sq ft)'), _sqft,
          hint: t('जैसे - 250', 'e.g. 250'),
          icon: Icons.square_foot,
          keyboard: TextInputType.number,
          maxLength: 5,
          digitsOnly: true),
      _field(t('मंज़िल', 'Floor'), _floor,
          hint: t('जैसे - 1st Floor', 'e.g. 1st Floor'),
          icon: Icons.apartment,
          maxLength: 20),

      // विवरण / नियम
      _field(t('विवरण / नियम', 'Description / Rules'), _desc,
          hint: t(
              'जैसे - बेड, अलमारी, पानी, बिजली अलग, नियम आदि...',
              'e.g. Bed, wardrobe, water, electricity separate, rules etc...'),
          maxLength: 500,
          maxLines: 4),

      // संपर्क (कॉल / WhatsApp)
      _label(t('नाम / WhatsApp', 'Name / WhatsApp')),
      _field(t('नाम', 'Name'), _name,
          hint: t('जैसे - राजेश शर्मा', 'e.g. Rajesh Sharma'),
          icon: Icons.person,
          maxLength: 40),
      _field(t('WhatsApp नंबर', 'WhatsApp number'), _whatsapp,
          hint: t('खाली छोड़ें तो ऊपर वाला मोबाइल नंबर चलेगा',
              'Leave empty to use the mobile number above'),
          icon: Icons.chat,
          keyboard: TextInputType.phone,
          maxLength: 10,
          digitsOnly: true),
      const SizedBox(height: 4),

      // पूरा पता (सिर्फ मालिक/एडमिन को दिखता है)
      _field(t('पूरा पता', 'Full address'), _address,
          hint: t('मकान नंबर, गली, मोहल्ला...',
              'House number, street, locality...'),
          icon: Icons.home_outlined,
          maxLength: 150,
          maxLines: 3),
      _field(t('नज़दीकी लैंडमार्क', 'Nearby landmark'), _landmark,
          hint: t('जैसे - रानी ताल के पास', 'e.g. Near Rani Tal'),
          icon: Icons.flag_outlined,
          maxLength: 60),
    ];
  }
}
