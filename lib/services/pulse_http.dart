import 'package:dio/dio.dart';

/// На нативных платформах Dio уже учитывает followRedirects в адаптере.
Dio createPulseDio([BaseOptions? options]) => Dio(options);
