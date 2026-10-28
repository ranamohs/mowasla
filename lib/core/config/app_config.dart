import 'dart:io';

abstract final class AppConfig {
  static const String productionBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://mowasla.nivex.com.eg/public/index.php',
  );

  static const String developmentBaseUrl = String.fromEnvironment(
    'DEV_API_BASE_URL',
    defaultValue: 'http://mowasla.nivex.com.eg/public/index.php',
  );

  static const String mapProductionBaseUrl = String.fromEnvironment(
    'MAP_API_BASE_URL',
    defaultValue: 'http://mowasla.nivex.com.eg/MapBackEnd/index.php',
  );

  static const String mapDevelopmentBaseUrl = String.fromEnvironment(
    'DEV_MAP_API_BASE_URL',
    defaultValue: 'http://mowasla.nivex.com.eg/MapBackEnd/index.php',
  );

  static const bool useProduction = bool.fromEnvironment(
    'USE_PRODUCTION',
    defaultValue: false,
  );

  static String get apiBaseUrl {
    if (useProduction) {
      return productionBaseUrl;
    }

    if (const bool.fromEnvironment('dart.vm.product')) {
      return productionBaseUrl;
    }

    if (Platform.isAndroid || Platform.isIOS || Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      return developmentBaseUrl;
    }

    return developmentBaseUrl;
  }

  static String get mapApiBaseUrl {
    if (useProduction) {
      return mapProductionBaseUrl;
    }

    if (const bool.fromEnvironment('dart.vm.product')) {
      return mapProductionBaseUrl;
    }

    if (Platform.isAndroid || Platform.isIOS || Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      return mapDevelopmentBaseUrl;
    }

    return mapDevelopmentBaseUrl;
  }
}
