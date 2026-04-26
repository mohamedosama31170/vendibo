import 'dart:async';
import 'dart:io';
import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';
import 'app_constants.dart';

class VendiboViewApp extends StatefulWidget {
  const VendiboViewApp({super.key});

  @override
  State<VendiboViewApp> createState() => _VendiboViewAppState();
}

class _VendiboViewAppState extends State<VendiboViewApp> {
  InAppWebViewController? webViewController;
  ChromeSafariBrowser? _safariForApple;
  StreamSubscription? _deepLinkSub;

  double _progress = 0;
  String? _errorMessage;

  static const String _chromeUA =
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) '
      'AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/124.0.0.0 Mobile Safari/537.36';

  @override
  void initState() {
    super.initState();
    _initDeepLinkListener();
  }

  @override
  void dispose() {
    _deepLinkSub?.cancel();
    super.dispose();
  }

  void _initDeepLinkListener() {
    final appLinks = AppLinks();

    appLinks.getInitialLink().then((uri) {
      if (uri != null) _handleDeepLink(uri);
    });

    _deepLinkSub = appLinks.uriLinkStream.listen(
      _handleDeepLink,
      onError: (err) => debugPrint('❌ Deep Link error: $err'),
    );
  }

  void _handleDeepLink(Uri uri) {
    debugPrint('🔗 Deep Link received: $uri');
    if (uri.scheme == 'vendibo-app') {
      _safariForApple?.close();
      _safariForApple = null;

      if (mounted) {
        webViewController?.loadUrl(
          urlRequest: URLRequest(url: WebUri(AppConstants.initialUrl)),
        );
      }
    }
  }

  Future<void> _openAppleInSafari(String url) async {
    _safariForApple = ChromeSafariBrowser();
    await _safariForApple!.open(
      url: WebUri(url),
      settings: ChromeSafariBrowserSettings(
        shareState: CustomTabsShareState.SHARE_STATE_OFF,
        showTitle: false,
        dismissButtonStyle: DismissButtonStyle.CLOSE,
        barCollapsingEnabled: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (await webViewController?.canGoBack() ?? false) {
          webViewController?.goBack();
        } else {
          exit(0);
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              // Loading bar
              _progress < 1.0
                  ? LinearProgressIndicator(
                      value: _progress,
                      color: AppConstants.primaryColor,
                      backgroundColor: Colors.transparent,
                      minHeight: 3,
                    )
                  : const SizedBox.shrink(),

              Expanded(
                child: Stack(
                  children: [
                    InAppWebView(
                      initialUrlRequest: URLRequest(
                        url: WebUri(AppConstants.initialUrl),
                      ),
                      initialSettings: InAppWebViewSettings(
                        useShouldOverrideUrlLoading: true,
                        javaScriptEnabled: true,
                        userAgent: _chromeUA,
                        allowsInlineMediaPlayback: true,
                        mediaPlaybackRequiresUserGesture: false,
                        useHybridComposition: true,
                        supportMultipleWindows: true,
                        domStorageEnabled: true,
                        databaseEnabled: true,
                        thirdPartyCookiesEnabled: true,
                        cacheEnabled: true,
                        javaScriptCanOpenWindowsAutomatically: true,
                      ),

                      onWebViewCreated: (controller) {
                        webViewController = controller;
                      },

                      onLoadStart: (controller, url) {
                        debugPrint('📄 STARTED: $url');
                        setState(() {
                          _errorMessage = null;
                          _progress = 0;
                        });
                      },

                      onProgressChanged: (controller, progress) {
                        setState(() => _progress = progress / 100);
                      },

                      onLoadStop: (controller, url) {
                        debugPrint('✅ FINISHED: $url');
                        setState(() => _progress = 1.0);
                      },

                      onLoadError: (controller, url, code, message) {
                        if (message.contains('ERR_UNKNOWN_URL_SCHEME') ||
                            message.contains('ERR_BLOCKED_BY_CLIENT') ||
                            message.contains('ERR_BLOCKED_BY_RESPONSE')) {
                          return;
                        }

                        setState(() => _errorMessage = message);
                      },

                      shouldOverrideUrlLoading: (controller, navigationAction) async {
                        final uri = navigationAction.request.url;
                        final url = uri?.toString() ?? '';

                        debugPrint('🔗 URL: $url');

                        if (url.contains('appleid.apple.com')) {
                          debugPrint('🍎 Apple Sign-In → SafariBrowser');
                          await _openAppleInSafari(url);
                          return NavigationActionPolicy.CANCEL;
                        }

                        if (![
                          'http',
                          'https',
                          'file',
                          'chrome',
                          'data',
                          'javascript',
                          'about',
                        ].contains(uri?.scheme)) {
                          if (uri != null && await canLaunchUrl(uri)) {
                            await launchUrl(
                              uri,
                              mode: LaunchMode.externalApplication,
                            );
                          }
                          return NavigationActionPolicy.CANCEL;
                        }

                        return NavigationActionPolicy.ALLOW;
                      },

                      onCreateWindow: (controller, createWindowAction) async {
                        debugPrint(
                          '🪟 window.open: ${createWindowAction.request.url}',
                        );
                        if (!mounted) return false;
                        showDialog(
                          context: context,
                          barrierDismissible: true,
                          builder: (_) => WindowPopup(
                            createWindowAction: createWindowAction,
                          ),
                        );
                        return true;
                      },
                    ),

                    if (_errorMessage != null) _buildErrorWidget(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorWidget() {
    return Container(
      color: Colors.white,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: 150,
                width: 150,
                child: Image.asset(AppConstants.splashScreenImage),
              ),
              const SizedBox(height: 16),
              const Text(
                'حدث خطأ في تحميل الصفحة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  color: Colors.black54,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () => webViewController?.reload(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppConstants.primaryColor,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                ),
                icon: const Icon(Icons.refresh, color: Colors.white, size: 18),
                label: const Text(
                  'إعادة المحاولة',
                  style: TextStyle(fontFamily: 'Cairo', color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class WindowPopup extends StatelessWidget {
  final CreateWindowAction createWindowAction;

  const WindowPopup({super.key, required this.createWindowAction});

  static const String _chromeUA =
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) '
      'AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/124.0.0.0 Mobile Safari/537.36';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppConstants.primaryColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'تسجيل الدخول',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ),
      body: InAppWebView(
        windowId: createWindowAction.windowId,
        initialSettings: InAppWebViewSettings(
          userAgent: _chromeUA,
          javaScriptEnabled: true,
          domStorageEnabled: true,
          thirdPartyCookiesEnabled: true,
          supportMultipleWindows: true,
          javaScriptCanOpenWindowsAutomatically: true,
        ),
        onCloseWindow: (controller) {
          Navigator.of(context).pop();
        },
      ),
    );
  }
}
