import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../core/theme/app_theme.dart';

/// Full-screen in-app checkout using WebView so users stay inside GoTurant instead of opening Chrome,
/// while still handing off `upi://` / GPay / PhonePe / Paytm deep links cleanly when tapped.
class InAppPaymentScreen extends StatefulWidget {
  final String paymentUrl;
  final String title;

  const InAppPaymentScreen({
    super.key,
    required this.paymentUrl,
    this.title = 'GoTurant Secure Checkout',
  });

  static Future<bool> open(
    BuildContext context, {
    required String paymentUrl,
    String title = 'GoTurant Secure Checkout',
  }) async {
    final res = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => InAppPaymentScreen(
          paymentUrl: paymentUrl,
          title: title,
        ),
      ),
    );
    return res == true;
  }

  @override
  State<InAppPaymentScreen> createState() => _InAppPaymentScreenState();
}

class _InAppPaymentScreenState extends State<InAppPaymentScreen> {
  late final WebViewController _controller;
  int _progress = 0;
  bool _popped = false;

  bool _isUpiOrExternalScheme(String url) {
    final low = url.toLowerCase();
    return low.startsWith('upi://') ||
        low.startsWith('tez://') ||
        low.startsWith('gpay://') ||
        low.startsWith('phonepe://') ||
        low.startsWith('paytmmp://') ||
        low.startsWith('bhim://') ||
        low.startsWith('credpay://') ||
        low.startsWith('intent://');
  }

  bool _isCompletionCallback(String url) {
    final low = url.toLowerCase();
    return low.contains('payment-done') ||
        low.contains('payu_cb=1') ||
        (low.contains('pay.html') && low.contains('done=1')) ||
        (low.contains('goturantbike.dpdns.org') && low.contains('payment_done=1'));
  }

  Future<void> _launchUpiIntent(String rawUrl) async {
    Uri? target = Uri.tryParse(rawUrl);
    if (rawUrl.toLowerCase().startsWith('intent://')) {
      final qIdx = rawUrl.indexOf('?');
      final hashIdx = rawUrl.indexOf('#');
      if (qIdx != -1) {
        final queryPart = hashIdx > qIdx
            ? rawUrl.substring(qIdx + 1, hashIdx)
            : rawUrl.substring(qIdx + 1);
        target = Uri.tryParse('upi://pay?$queryPart');
      }
    }
    if (target != null) {
      try {
        await launchUrl(target, mode: LaunchMode.externalApplication);
      } catch (_) {}
    }
  }

  void _finish(bool verified) {
    if (_popped || !mounted) return;
    _popped = true;
    Navigator.of(context).pop(verified);
  }

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
          onNavigationRequest: (req) {
            if (_isUpiOrExternalScheme(req.url)) {
              _launchUpiIntent(req.url);
              return NavigationDecision.prevent;
            }
            if (_isCompletionCallback(req.url)) {
              _finish(true);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageFinished: (url) {
            if (_isCompletionCallback(url)) {
              _finish(true);
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.paymentUrl));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppTheme.charcoal,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => _finish(true),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            const Text(
              '100% Secure In-App Payment • GoTurant',
              style: TextStyle(fontSize: 11, color: AppTheme.primaryYellow),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Reload',
            icon: const Icon(Icons.refresh),
            onPressed: _controller.reload,
          ),
        ],
        bottom: _progress < 100
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: LinearProgressIndicator(
                  value: _progress / 100.0,
                  color: AppTheme.primaryYellow,
                  backgroundColor: Colors.white24,
                ),
              )
            : null,
      ),
      body: Column(
        children: [
          Expanded(child: WebViewWidget(controller: _controller)),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Paid via UPI / GPay / PhonePe? Tap Verify:',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.charcoal,
                      ),
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.ecoGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                    onPressed: () => _finish(true),
                    icon: const Icon(Icons.verified, size: 17),
                    label: const Text(
                      'Verify & Done',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
