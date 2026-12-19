import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';

import 'controllers/auth_controller.dart';
import 'controllers/booking_controller.dart';
import 'controllers/customer_controller.dart';
import 'controllers/queue_controller.dart';
import 'controllers/report_controller.dart';
import 'controllers/ticket_controller.dart';
import 'core/api_client.dart';
import 'core/cache_service.dart';
import 'core/desktop_window.dart';
import 'core/theme.dart';
import 'screens/home_gate.dart';
import 'services/auth_service.dart';
import 'services/booking_service.dart';
import 'services/customer_service.dart';
import 'services/deal_service.dart';
import 'services/queue_service.dart';
import 'services/report_service.dart';
import 'services/reservation_service.dart';
import 'services/ticket_service.dart';
import 'services/visit_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  final cacheBox = await Hive.openBox<String>(CacheService.boxName);
  await setupDesktopWindow();
  runApp(CrmAhmedApp(api: ApiClient(), cache: CacheService(cacheBox)));
}

class CrmAhmedApp extends StatelessWidget {
  const CrmAhmedApp({super.key, required this.api, required this.cache});

  final ApiClient api;
  final CacheService cache;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: api),
        Provider<CacheService>.value(value: cache),
        ChangeNotifierProvider(
          create: (_) => AuthController(AuthService(api))..bootstrap(),
        ),
        ChangeNotifierProvider(
          create: (_) => BookingController(
            BookingService(api),
            cache: cache,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => CustomerController(
            customerService: CustomerService(api),
            visitService: VisitService(api),
            dealService: DealService(api),
            reservationService: ReservationService(api),
            cache: cache,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => ReportController(ReportService(api)),
        ),
        ChangeNotifierProvider(
          create: (_) => TicketController(TicketService(api)),
        ),
        ChangeNotifierProvider(
          create: (_) => QueueController(
            queueService: QueueService(api),
            customerService: CustomerService(api),
            cache: cache,
          ),
        ),
      ],
      child: MaterialApp(
        title: 'نظام ادارة حجوزات عيادة الفيروز',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const HomeGate(),
      ),
    );
  }
}
