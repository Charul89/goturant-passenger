enum AppLanguage { en, hi }

class AppStrings {
  AppStrings._();

  static const Map<String, Map<AppLanguage, String>> _map = {
    'appTitle': {AppLanguage.en: 'GoTurant', AppLanguage.hi: 'गोटुरंत'},
    'loginTitle': {AppLanguage.en: 'Welcome to GoTurant', AppLanguage.hi: 'GoTurant में आपका स्वागत है'},
    'loginSub': {
      AppLanguage.en: 'Book E-Rickshaw, Auto, Bike & Cab with live safety',
      AppLanguage.hi: 'ई-रिक्शा, ऑटो, बाइक और कैब सुरक्षित बुक करें',
    },
    'enterPhone': {AppLanguage.en: '10-digit Mobile Number', AppLanguage.hi: '10-अंकों का मोबाइल नंबर'},
    'continueGoogle': {AppLanguage.en: 'Continue with Google', AppLanguage.hi: 'Google से लॉगिन करें'},
    'getOtpWhatsapp': {AppLanguage.en: 'Get OTP on WhatsApp', AppLanguage.hi: 'WhatsApp पर OTP पाएं'},
    'getOtpSms': {AppLanguage.en: 'Get OTP on SMS', AppLanguage.hi: 'SMS पर OTP पाएं'},
    'verifyOtp': {AppLanguage.en: 'Verify & Continue', AppLanguage.hi: 'सत्यापित करें और आगे बढ़ें'},
    'resendOtp': {AppLanguage.en: 'Resend OTP', AppLanguage.hi: 'OTP दोबारा भेजें'},
    'bookRide': {AppLanguage.en: 'Book Ride', AppLanguage.hi: 'राइड बुक करें'},
    'sosEmergency': {AppLanguage.en: 'SOS Safety', AppLanguage.hi: 'SOS सुरक्षा'},
    'wallet': {AppLanguage.en: 'Wallet', AppLanguage.hi: 'वॉलेट'},
    'history': {AppLanguage.en: 'Rides', AppLanguage.hi: 'राइड्स'},
    'profile': {AppLanguage.en: 'Account', AppLanguage.hi: 'अकाउंट'},
    'home': {AppLanguage.en: 'Home', AppLanguage.hi: 'होम'},
  };

  static String get(AppLanguage lang, String key) =>
      _map[key]?[lang] ?? _map[key]?[AppLanguage.en] ?? key;
}
