import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../services/app_service.dart';
import '../state/app_list_provider.dart';
import '../state/pro_providers.dart';

const List<String> kWeatherStyles = [
  'glass_card',
  'ambient_orb',
  'minimal_type',
  'neon_pill',
];

String _nextWeatherStyle(String current) {
  final idx = kWeatherStyles.indexOf(current);
  if (idx < 0) return kWeatherStyles.first;
  return kWeatherStyles[(idx + 1) % kWeatherStyles.length];
}

Color _conditionAccent(String code) {
  if (code == '113') return const Color(0xFFFFB74D); // clear sun gold
  if (code == '200' || code.startsWith('38') || code.startsWith('39')) {
    return const Color(0xFFA78BFA); // thunder violet
  }
  if (code.startsWith('29') ||
      code.startsWith('30') ||
      code.startsWith('35')) {
    return const Color(0xFF38BDF8); // rain sky blue
  }
  return const Color(0xFF93C5FD); // clouds / calm frost
}

class WeatherInfo {
  const WeatherInfo({
    required this.city,
    required this.cityName,
    required this.temperatureC,
    required this.condition,
    required this.conditionCode,
    required this.lastFetched,
  });

  final String city;
  final String? cityName;
  final double temperatureC;
  final String condition;
  final String conditionCode;
  final DateTime lastFetched;

  String get shortCondition {
    final normalized = condition.trim();
    if (normalized.isEmpty) return 'CLEAR';
    return normalized.split(' ').first.toUpperCase();
  }
}

String? _cachedLocationName;
DateTime? _cachedLocationNameAt;
LatLng? _cachedLocation;

final weatherInfoProvider = StreamProvider.autoDispose<WeatherInfo?>((
  ref,
) async* {
  final isar = await ref.watch(isarProvider.future);
  final appService = ref.watch(appServiceProvider);

  var disposed = false;
  ref.onDispose(() {
    disposed = true;
  });

  WeatherInfo? latest;
  final cached = await isar.weatherCacheDbs.get(1);
  if (cached != null) {
    latest = WeatherInfo(
      city: cached.city,
      cityName: cached.city,
      temperatureC: cached.temperature,
      condition: cached.condition,
      conditionCode: cached.conditionCode,
      lastFetched: cached.lastFetched,
    );
    yield latest;
  } else {
    yield null;
  }

  while (!disposed) {
    var success = false;
    try {
      final fresh = await _fetchWeatherInfo(appService);
      if (disposed) break;
      if (fresh != null) {
        await isar.writeTxn(() async {
          await isar.weatherCacheDbs.put(
            WeatherCacheDb()
              ..id = 1
              ..city = fresh.city
              ..temperature = fresh.temperatureC
              ..condition = fresh.condition
              ..conditionCode = fresh.conditionCode
              ..lastFetched = fresh.lastFetched,
          );
        });
        latest = fresh;
        success = true;
        yield fresh;
      }
    } catch (_) {
      success = false;
    }

    if (!success && latest == null) {
      yield null;
    }

    if (disposed) break;
    await Future<void>.delayed(
      success ? const Duration(minutes: 30) : const Duration(minutes: 2),
    );
  }
});

Future<WeatherInfo?> _fetchWeatherInfo(AppService appService) async {
  final location = await appService.getDeviceLocation();
  // Prefer reliable Open-Meteo API when coordinates are available; fall back to wttr.in.
  if (location != null) {
    final openMeteo = await _fetchOpenMeteoWeather(appService, location);
    if (openMeteo != null) return openMeteo;
  }

  final payload = await _fetchWttrPayload(location);
  if (payload == null) {
    return null;
  }

  final currentList = payload['current_condition'] as List<dynamic>?;
  if (currentList == null || currentList.isEmpty) {
    return null;
  }
  final first = currentList.first;
  if (first is! Map<String, dynamic>) {
    return null;
  }
  final current = first;

  final tempText = current['temp_C']?.toString() ?? '0';
  final temperatureC = double.tryParse(tempText) ?? 0;

  final weatherDesc = current['weatherDesc'] as List<dynamic>?;
  String condition = 'Clear';
  if (weatherDesc != null && weatherDesc.isNotEmpty) {
    final first = weatherDesc.first;
    if (first is Map<String, dynamic>) {
      condition = first['value']?.toString() ?? 'Clear';
    }
  }

  final conditionCode = current['weatherCode']?.toString() ?? '';
  final city = await _getCityName(appService, location, payload);

  return WeatherInfo(
    city: city,
    cityName: city,
    temperatureC: temperatureC,
    condition: condition,
    conditionCode: conditionCode,
    lastFetched: DateTime.now(),
  );
}

Future<WeatherInfo?> _fetchOpenMeteoWeather(
  AppService appService,
  LatLng location,
) async {
  try {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': location.latitude.toStringAsFixed(4),
      'longitude': location.longitude.toStringAsFixed(4),
      'current': 'temperature_2m,weather_code',
      'timezone': 'auto',
    });
    final response = await http.get(uri).timeout(const Duration(seconds: 10));
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return null;
    final current = decoded['current'];
    if (current is! Map<String, dynamic>) return null;
    final temp = (current['temperature_2m'] as num?)?.toDouble();
    final wmo = (current['weather_code'] as num?)?.toInt() ?? 0;
    if (temp == null) return null;

    final (condition, wttrCode) = _mapWmoCode(wmo);
    final city = await _getCityName(appService, location, const {});
    return WeatherInfo(
      city: city,
      cityName: city,
      temperatureC: temp,
      condition: condition,
      conditionCode: wttrCode,
      lastFetched: DateTime.now(),
    );
  } catch (_) {
    return null;
  }
}

(String, String) _mapWmoCode(int code) {
  if (code == 0) return ('Clear', '113');
  if (code == 1 || code == 2) return ('Partly Cloudy', '116');
  if (code == 3) return ('Cloudy', '122');
  if (code == 45 || code == 48) return ('Fog', '248');
  if (code >= 51 && code <= 67) return ('Rain', '296');
  if (code >= 71 && code <= 77) return ('Snow', '326');
  if (code >= 80 && code <= 82) return ('Showers', '353');
  if (code >= 85 && code <= 86) return ('Snow Showers', '368');
  if (code >= 95) return ('Thunderstorm', '200');
  return ('Clear', '113');
}

Future<String> _getCityName(
  AppService appService,
  LatLng? location,
  Map<String, dynamic> payload,
) async {
  final now = DateTime.now();

  if (_cachedLocation != null && location != null) {
    final movedKm = _distanceKm(_cachedLocation!, location);
    if (movedKm > 1.5) {
      _cachedLocationName = null;
      _cachedLocationNameAt = null;
    }
  }

  if (_cachedLocationName != null && _cachedLocationNameAt != null) {
    if (now.difference(_cachedLocationNameAt!) < const Duration(minutes: 20)) {
      return _cachedLocationName!;
    }
  }

  if (location != null) {
    final resolved = await appService.getLocationName(
      location.latitude,
      location.longitude,
    );
    final city = resolved?.trim();
    if (city != null && city.isNotEmpty && city.toLowerCase() != 'unknown') {
      _cachedLocation = location;
      _cachedLocationName = city;
      _cachedLocationNameAt = now;
      return city;
    }
  }

  final cached = _extractCity(payload);
  if (cached != null && cached.isNotEmpty) {
    _cachedLocation = location;
    _cachedLocationName = cached;
    _cachedLocationNameAt = now;
    return cached;
  }

  return _cachedLocationName ?? 'Current';
}

double _distanceKm(LatLng a, LatLng b) {
  const earthRadiusKm = 6371.0;
  final dLat = _degToRad(b.latitude - a.latitude);
  final dLon = _degToRad(b.longitude - a.longitude);
  final lat1 = _degToRad(a.latitude);
  final lat2 = _degToRad(b.latitude);

  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLon / 2), 2);
  final c = 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
  return earthRadiusKm * c;
}

double _degToRad(double degrees) => degrees * (math.pi / 180.0);

Future<Map<String, dynamic>?> _fetchWttrPayload(LatLng? location) async {
  final uri = location == null
      ? Uri.parse('https://wttr.in/?format=j1')
      : Uri.parse(
          'https://wttr.in/${location.latitude.toStringAsFixed(4)},${location.longitude.toStringAsFixed(4)}?format=j1',
        );

  final response = await http.get(uri).timeout(const Duration(seconds: 12));
  if (response.statusCode < 200 || response.statusCode >= 300) {
    return null;
  }

  final decoded = jsonDecode(response.body);
  if (decoded is Map<String, dynamic>) {
    return decoded;
  }
  return null;
}

String? _extractCity(Map<String, dynamic> payload) {
  final nearestAreas = payload['nearest_area'] as List<dynamic>?;
  if (nearestAreas == null || nearestAreas.isEmpty) {
    return null;
  }

  final firstArea = nearestAreas.first;
  if (firstArea is! Map<String, dynamic>) {
    return null;
  }

  final areaNames = firstArea['areaName'] as List<dynamic>?;
  if (areaNames == null || areaNames.isEmpty) {
    return null;
  }

  final firstName = areaNames.first;
  if (firstName is! Map<String, dynamic>) {
    return null;
  }

  final city = firstName['value']?.toString().trim();
  if (city == null || city.isEmpty) {
    return null;
  }
  return city;
}

const Map<String, String> _weatherCodeToEmoji = <String, String>{
  '113': '☀️',
  '116': '⛅',
  '119': '☁️',
  '122': '☁️',
  '143': '☁️',
  '176': '🌧️',
  '179': '❄️',
  '182': '🌨️',
  '185': '🌨️',
  '200': '⛈️',
  '227': '❄️',
  '230': '❄️',
  '248': '☁️',
  '260': '☁️',
  '263': '🌧️',
  '266': '🌧️',
  '281': '🌨️',
  '284': '🌨️',
  '293': '🌧️',
  '296': '🌧️',
  '299': '🌧️',
  '302': '🌧️',
  '305': '🌧️',
  '308': '🌧️',
  '311': '🌨️',
  '314': '🌨️',
  '317': '🌨️',
  '320': '🌨️',
  '323': '❄️',
  '326': '❄️',
  '329': '❄️',
  '332': '❄️',
  '335': '❄️',
  '338': '❄️',
  '350': '🌨️',
  '353': '🌧️',
  '356': '🌧️',
  '359': '🌧️',
  '362': '🌨️',
  '365': '🌨️',
  '368': '❄️',
  '371': '❄️',
  '374': '🌨️',
  '377': '🌨️',
  '386': '⛈️',
  '389': '⛈️',
  '392': '⛈️',
  '395': '⛈️',
};

String _weatherEmoji(String code) {
  return _weatherCodeToEmoji[code] ?? '⛅';
}

final weatherRefreshingProvider = StateProvider<bool>((ref) => false);

class WeatherWidget extends ConsumerStatefulWidget {
  const WeatherWidget({super.key});

  @override
  ConsumerState<WeatherWidget> createState() => _WeatherWidgetState();
}

class _WeatherWidgetState extends ConsumerState<WeatherWidget> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_ensureLocationPermissionAndRefresh);
  }

  Future<void> _ensureLocationPermissionAndRefresh() async {
    final appService = ref.read(appServiceProvider);
    await appService.requestLocationPermission();
    if (!mounted) {
      return;
    }
    ref.invalidate(weatherInfoProvider);
  }

  @override
  Widget build(BuildContext context) {
    final weather = ref.watch(weatherInfoProvider).valueOrNull;
    final isRefreshing = ref.watch(weatherRefreshingProvider);
    final weatherStyle =
        ref.watch(proConfigProvider).valueOrNull?.weatherStyle ?? 'glass_card';

    ref.listen<AsyncValue<WeatherInfo?>>(weatherInfoProvider, (previous, next) {
      if (next.hasValue && next.value != null && isRefreshing) {
        ref.read(weatherRefreshingProvider.notifier).state = false;
      }
    });

    final emoji = weather == null
        ? '🌡️'
        : _weatherEmoji(weather.conditionCode);
    final tempLabel = weather == null
        ? '--°'
        : '${weather.temperatureC.round()}°';
    final condition = weather?.shortCondition ?? 'LOADING';
    final cityName = weather?.cityName;
    final accent = _conditionAccent(weather?.conditionCode ?? '116');

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () async {
        ref.read(weatherRefreshingProvider.notifier).state = true;
        await _ensureLocationPermissionAndRefresh();
      },
      onDoubleTap: () async {
        unawaited(HapticFeedback.selectionClick());
        await ref
            .read(proConfigProvider.notifier)
            .setWeatherStyle(_nextWeatherStyle(weatherStyle));
      },
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: KeyedSubtree(
          key: ValueKey<String>(weatherStyle),
          child: switch (weatherStyle) {
            'ambient_orb' => _buildAmbientOrb(
              emoji: emoji,
              tempLabel: tempLabel,
              cityName: cityName,
              condition: condition,
              isRefreshing: isRefreshing,
              accent: accent,
            ),
            'minimal_type' => _buildMinimalType(
              emoji: emoji,
              tempLabel: tempLabel,
              cityName: cityName,
              condition: condition,
              isRefreshing: isRefreshing,
              accent: accent,
            ),
            'neon_pill' => _buildHorizonPill(
              emoji: emoji,
              tempLabel: tempLabel,
              cityName: cityName,
              condition: condition,
              isRefreshing: isRefreshing,
              accent: accent,
            ),
            _ => _buildGlassCard(
              emoji: emoji,
              tempLabel: tempLabel,
              cityName: cityName,
              condition: condition,
              isRefreshing: isRefreshing,
              accent: accent,
            ),
          },
        ),
      ),
    );
  }

  Widget _buildLoader(Color color, {double size = 18}) => SizedBox(
    width: size,
    height: size,
    child: CircularProgressIndicator(
      strokeWidth: 2,
      valueColor: AlwaysStoppedAnimation<Color>(color),
    ),
  );

  Widget _buildGlassCard({
    required String emoji,
    required String tempLabel,
    required String? cityName,
    required String condition,
    required bool isRefreshing,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.16),
            Colors.white.withValues(alpha: 0.08),
          ],
        ),
        border: Border.all(
          color: accent.withValues(alpha: 0.28),
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          isRefreshing
              ? _buildLoader(Colors.white, size: 20)
              : Text(emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(height: 2),
          Text(
            tempLabel,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          if (cityName != null && cityName.isNotEmpty) ...[
            const SizedBox(height: 1),
            Text(
              cityName,
              style: TextStyle(
                fontSize: 10.5,
                color: Colors.white.withValues(alpha: 0.62),
              ),
            ),
          ],
          const SizedBox(height: 1),
          Text(
            condition,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: accent.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }

  /// Theme 2: Circular atmospheric weather dial with glowing condition ring.
  Widget _buildAmbientOrb({
    required String emoji,
    required String tempLabel,
    required String? cityName,
    required String condition,
    required bool isRefreshing,
    required Color accent,
  }) {
    return Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.3, -0.35),
          colors: [
            accent.withValues(alpha: 0.26),
            const Color(0xCC11131C),
            const Color(0xE60A0B10),
          ],
        ),
        border: Border.all(color: accent.withValues(alpha: 0.55), width: 1.5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          isRefreshing
              ? _buildLoader(accent, size: 16)
              : Text(emoji, style: const TextStyle(fontSize: 17)),
          Text(
            tempLabel,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              height: 1.08,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            (cityName != null && cityName.isNotEmpty) ? cityName : condition,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.65),
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }

  /// Theme 3: Frameless editorial typography — zero box, ultra clean!
  Widget _buildMinimalType({
    required String emoji,
    required String tempLabel,
    required String? cityName,
    required String condition,
    required bool isRefreshing,
    required Color accent,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, right: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 6),
                child: isRefreshing
                    ? _buildLoader(accent, size: 14)
                    : Text(emoji, style: const TextStyle(fontSize: 18)),
              ),
              Text(
                tempLabel,
                style: const TextStyle(
                  fontSize: 38,
                  fontWeight: FontWeight.w300,
                  color: Colors.white,
                  height: 0.96,
                  letterSpacing: -1.5,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            condition,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.4,
              color: accent,
            ),
          ),
          if (cityName != null && cityName.isNotEmpty)
            Text(
              cityName.toUpperCase(),
              style: TextStyle(
                fontSize: 9.5,
                letterSpacing: 1.1,
                color: Colors.white.withValues(alpha: 0.52),
              ),
            ),
        ],
      ),
    );
  }

  /// Theme 4: Sleek compact horizontal horizon pill reactive to sky condition.
  Widget _buildHorizonPill({
    required String emoji,
    required String tempLabel,
    required String? cityName,
    required String condition,
    required bool isRefreshing,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: 0.24),
            const Color(0xB811131C),
          ],
        ),
        border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          isRefreshing
              ? _buildLoader(accent, size: 15)
              : Text(emoji, style: const TextStyle(fontSize: 17)),
          const SizedBox(width: 7),
          Text(
            tempLabel,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 7),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                condition,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: accent,
                ),
              ),
              if (cityName != null && cityName.isNotEmpty)
                Text(
                  cityName,
                  style: TextStyle(
                    fontSize: 9,
                    color: Colors.white.withValues(alpha: 0.65),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
