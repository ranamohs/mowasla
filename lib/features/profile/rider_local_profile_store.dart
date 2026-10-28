import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../auth/data/rider_session_store.dart';

class RiderLocalProfileStore {
  static Future<String> persistProfileImage(String sourcePath) async {
    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      return sourcePath;
    }

    final documentsDirectory = await getApplicationDocumentsDirectory();
    final profileDirectory = Directory(
      '${documentsDirectory.path}${Platform.pathSeparator}profile',
    );

    if (!await profileDirectory.exists()) {
      await profileDirectory.create(recursive: true);
    }

    final extension = sourceFile.path.contains('.')
        ? sourceFile.path.split('.').last
        : 'jpg';
    final destinationPath =
        '${profileDirectory.path}${Platform.pathSeparator}rider_profile_image.$extension';
    final persistedFile = await sourceFile.copy(destinationPath);

    await RiderSessionStore.updateUser({
      'image_path': persistedFile.path,
    });

    return persistedFile.path;
  }
}
