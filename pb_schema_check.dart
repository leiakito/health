import 'package:pocketbase/pocketbase.dart';

void main() async {
  final pb = PocketBase('http://localhost:8090');
  try {
    await pb.admins.authWithPassword('admin@example.com', 'admin123456');
    final collections = await pb.collections.getList();
    for (final col in collections.items) {
      if (col.name == 'daily_health_records') {
        print('Collection ID: ${col.id}');
        print('Existing fields:');
        for (final field in col.fields) {
          print('  ${field.name} (${field.type})');
        }
      }
    }
  } catch (e) {
    print('Error: $e');
  }
}
