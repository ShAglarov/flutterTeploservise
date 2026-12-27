# teploservice_flutter

## Аудио в Linux

Для сборки приложения с плеером WhatsApp нужен GStreamer. В Ubuntu и Debian
первые два пакета содержат заголовочные файлы для сборки. Остальные добавляют
поддержку воспроизведения, в том числе голосовых сообщений Ogg/Opus и аудио AAC.

```sh
sudo apt-get install libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev \
  gstreamer1.0-plugins-base gstreamer1.0-plugins-good gstreamer1.0-libav
```

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
