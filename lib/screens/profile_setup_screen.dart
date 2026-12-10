import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../state/passenger_controller.dart';

class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _nameCtrl = TextEditingController();
  final _emgNameCtrl = TextEditingController();
  final _emgPhoneCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  String _gender = 'male';
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final n = context.read<PassengerController>().profile?.fullName.trim() ?? '';
      if (n.isNotEmpty && _nameCtrl.text.isEmpty) {
        _nameCtrl.text = n;
      }
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emgNameCtrl.dispose();
    _emgPhoneCtrl.dispose();
    _refCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_nameCtrl.text.trim().isEmpty || _emgPhoneCtrl.text.trim().length < 10) {
      setState(() {
        _error = 'Please enter your name and a 10-digit Emergency Contact number.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final err = await context.read<PassengerController>().saveProfile(
          fullName: _nameCtrl.text,
          gender: _gender,
          emergencyName: _emgNameCtrl.text,
          emergencyPhone: _emgPhoneCtrl.text,
          referredByCode: _refCtrl.text,
        );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Create GoTurant Account')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text(
            'Complete your GoTurant profile and add an Emergency Contact for SOS safety.',
            style: TextStyle(color: AppTheme.mutedText, fontSize: 13),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Full Name *'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _gender,
            decoration: const InputDecoration(labelText: 'Gender'),
            items: const [
              DropdownMenuItem(value: 'male', child: Text('Male')),
              DropdownMenuItem(value: 'female', child: Text('Female')),
              DropdownMenuItem(value: 'other', child: Text('Other')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _gender = v);
            },
          ),
          const SizedBox(height: 16),
          const Text(
            'Emergency SOS Contact',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _emgNameCtrl,
            decoration: const InputDecoration(
                labelText: 'Contact Name (e.g. Father / Friend)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _emgPhoneCtrl,
            keyboardType: TextInputType.phone,
            maxLength: 10,
            decoration: const InputDecoration(
              labelText: 'Emergency Mobile Number *',
              prefixText: '+91 ',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _refCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'Friend Referral Code (Optional)',
              hintText: 'e.g. GT4512',
              helperText:
                  'Your friend gets ₹${ctrl.referralBonusAmount} after you complete ${ctrl.referralRequiredRides} ride(s)!',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppTheme.dangerRed)),
          ],
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: _saving ? null : _submit,
            child: Text(_saving ? 'Saving...' : 'Save & Start Booking'),
          ),
        ],
      ),
    );
  }
}
