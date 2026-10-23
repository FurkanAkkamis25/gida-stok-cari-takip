import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase istemcisi. Testlerde bu sağlayıcıya bağlı olanlar sahte veriyle değiştirilir.
final supabaseProvider = Provider<SupabaseClient>((ref) => Supabase.instance.client);
