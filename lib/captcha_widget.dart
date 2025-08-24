import 'package:cap_nurlnext_plugin/api/models/redeem_response.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api/api_client.dart';
import 'api/core/captcha_controller.dart';

class CaptchaWidget extends StatefulWidget {
  final String apiEndpoint;
  final int workerCount;
  final void Function(RedeemResponse result)? onSuccess;
  final Function(String error)? onError;
  final VoidCallback? onLoading;
  final VoidCallback? onVerifying;
  final void Function(String expiredToken)? onExpired; // 新增
  final http.Client? customHttpClient;

  const CaptchaWidget({
    super.key,
    required this.apiEndpoint,
    this.workerCount = 4,
    this.onSuccess,
    this.onError,
    this.onLoading,
    this.onVerifying,
    this.onExpired,
    this.customHttpClient,
  });

  @override
  State<CaptchaWidget> createState() => _CaptchaWidgetState();
}

class _CaptchaWidgetState extends State<CaptchaWidget> {
  late CaptchaController _controller;
  CaptchaState _currentState = CaptchaState.initial;
  double _progress = 0.0;
  String _message = 'I\'m a human';

  @override
  void initState() {
    super.initState();
    final apiClient = ApiClient(
      baseUrl: widget.apiEndpoint,
      customClient: widget.customHttpClient,
    );
    _controller = CaptchaController(
      apiClient: apiClient,
      workerCount: widget.workerCount,
    );

    _controller.stateStream.listen((state) {
      setState(() {
        _currentState = state;
        switch (state) {
          case CaptchaState.initial:
            _message = 'I\'m a human';
            break;
          case CaptchaState.loading:
            _message = 'Loading challenge...';
            widget.onLoading?.call();
            break;
          case CaptchaState.verifying:
            _message = 'Verifying...';
            widget.onVerifying?.call();
            break;
          case CaptchaState.success:
            _message = 'You\'re a human!';

            break;
          case CaptchaState.error:
            break;
        }
      });
    });

    _controller.progressStream.listen((progress) {
      setState(() {
        _progress = progress;
      });
    });

    _controller.errorStream.listen((error) {
      setState(() {
        _currentState = CaptchaState.error;
        _message = 'Error. Try again.';
      });
      widget.onError?.call(error);
    });

    _controller.successStream.listen((token) {
      widget.onSuccess?.call(token);

    });

    _controller.expiredStream.listen((expiredToken) {
      setState(() {
        _message = 'Verification expired';
      });
      widget.onExpired?.call(expiredToken); // 回调外部
    });

  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPressed() {
    if (_currentState != CaptchaState.loading &&
        _currentState != CaptchaState.verifying) {
      _controller.solve();
    }
  }

  @override
  Widget build(BuildContext context) {
    var isDark = Theme.of(context).brightness == Brightness.dark;
    Color backgroundColor = isDark ? Colors.black87 : Colors.white70;
    Color borderColor = isDark ? Colors.white : Colors.black12;
    Color textColor =
        Theme.of(context).textTheme.bodyMedium?.color ?? Colors.black87;
    Color progressColor = Theme.of(context).primaryColor;



    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(18),
      ),


      child: InkWell(
        onTap: _onPressed,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                child: _buildIcon(),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Stack(
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (_currentState == CaptchaState.verifying)
                              ? '$_message ${_progress.toStringAsFixed(0)}%'
                              : _message,
                          style: Theme.of(
                            context,
                          ).textTheme.labelLarge?.copyWith(
                            color: textColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),

                      ],
                    ),
                    Positioned(
                      right: 5,
                      bottom: 5,
                      child: Text(
                        "NurlSec",
                        style: TextStyle(
                          color: Colors.grey,
                          fontSize: 11,

                          decoration: TextDecoration.underline,

                          decorationColor: Colors.grey,

                          decorationStyle: TextDecorationStyle.solid,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIcon() {
    switch (_currentState) {
      case CaptchaState.initial:
      case CaptchaState.loading:
        return Container(
          width: 25,
          height: 25,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.grey, width: 1.3),
          ),
        );
      case CaptchaState.verifying:
        return SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            value:   _progress / 100,
            strokeWidth: 3.4,
            color: Theme.of(context).primaryColor,
          ),

        );
      case CaptchaState.success:
        return Icon(Icons.check, color: Colors.green);
      case CaptchaState.error:
        return Icon(Icons.close, color: Colors.red);
    }
  }
}
