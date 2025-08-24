import 'package:cap_nurlnext_plugin/captcha_widget.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CAP CAPTCHA Demo',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const MyHomePage(title: 'CAP CAPTCHA Integration Demo'),
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});

  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  String _status = 'Not started';
  String? _token;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: Text(widget.title),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const Text('Integrate CAP CAPTCHA:'),
            const SizedBox(height: 20),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: CaptchaWidget(
                apiEndpoint: 'https://captcha.gurl.eu.org',
                onSuccess: (result) {
                  setState(() {
                    _status = 'Success!';
                    print("验证成功: ${result.toJson()}");

                  });

                },
                onError: (String error) {
                  setState(() {
                    _status = 'Error: $error';
                  });
                },
                onLoading: () {
                  setState(() {
                    _status = 'Loading challenge...';
                  });
                },
                onVerifying: () {
                  setState(() {
                    _status = 'Verifying...';
                  });
                },
              ),
            ),
            const SizedBox(height: 20),
            Text('Status: $_status'),
            if (_token != null) Text('Token: $_token'),
          ],
        ),
      ),
    );
  }
}
