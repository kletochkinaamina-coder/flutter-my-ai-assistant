import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'data/chat_repository.dart';
import 'presentation/screens/welcome_screen.dart';

void main() {
  runApp(MyAiAssistantApp(repository: ApiChatRepository()));
}

class MyAiAssistantApp extends StatelessWidget {
  const MyAiAssistantApp({super.key, required this.repository});

  final ChatRepository repository;

  @override
  Widget build(BuildContext context) {
    return RepositoryProvider.value(
      value: repository,
      child: MaterialApp(
        title: 'Мой AI-помощник',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple), useMaterial3: true),
        darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple, brightness: Brightness.dark),
          useMaterial3: true,
        ),
        home: const WelcomeScreen(),
      ),
    );
  }
}
