import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'dart:async';
import 'dart:math' as math;
import 'config.dart';

// --- CONFIG + MODELS ---
class TruckProfile{final double height,width,length,weight;TruckProfile({required this.height,required this.width,required this.length,required this.weight});static TruckProfile defaultMan()=>TruckProfile(height:4.1,width:2.55,length:16.5,weight:28);}
class RouteResult{final double distanceKm,durationMin,fuelCost,tolls;RouteResult({required this.distanceKm,required this.durationMin,required this.fuelCost,required this.tolls});}

// --- ADS (BOTTOM ONLY) ---
class AdsService{
 static const String admobAppId="ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY";
 static const String bannerAdUnitId="ca-app-pub-XXXXXXXXXXXXXXXX/YYYYYYYYYY";
 static bool get isConfigured=>!bannerAdUnitId.contains("XXXX");
 static Future<void> init() async { await MobileAds.instance.initialize(); }
}

// --- ROUTING (Valhalla Truck) ---
class RoutingService{
 static Future<List<RouteResult>> getTruckRoutes({required String from,required String to,required TruckProfile truck}) async {
  final f=await _geo(from); final t=await _geo(to); if(f==null||t==null) return [];
  final body={"locations":[{"lat":f[0],"lon":f[1]},{"lat":t[0],"lon":t[1]}],"costing":"truck","costing_options":{"truck":{"height":truck.height,"width":truck.width,"length":truck.length,"weight":truck.weight}}};
  final res=await http.post(Uri.parse("https://valhalla1.openstreetmap.de/route"),headers:{"Content-Type":"application/json"},body:jsonEncode(body));
  if(res.statusCode!=200) return []; final j=jsonDecode(res.body); final sum=j["trip"]["legs"][0]["summary"];
  final km=(sum["length"] as num).toDouble(); final mins=((sum["time"] as num).toDouble())/60; final fuel=km/2.8*22.0;
  return [RouteResult(distanceKm:double.parse(km.toStringAsFixed(1)),durationMin:mins.roundToDouble(),fuelCost:fuel.roundToDouble(),tolls:0)];
 }
 static Future<List<double>?> _geo(String q) async { final r=await http.get(Uri.parse("https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(q)}&format=json&limit=1"),headers:{"User-Agent":"MilesAfricaNav/1.0"}); if(r.statusCode!=200) return null; final j=jsonDecode(r.body); if((j as List).isEmpty) return null; return [double.parse(j[0]["lat"]),double.parse(j[0]["lon"])]; }
}

// --- VOICE ---
class VoiceService{static final FlutterTts tts=FlutterTts(); static bool enabled=true; static String last=""; static bool initDone=false;
 static Future<void> init() async { if(initDone) return; await tts.setLanguage("en-ZA"); await tts.setSpeechRate(0.5); initDone=true; }
 static Future<void> speak(String t) async { if(!enabled||t==last) return; last=t; await tts.stop(); await tts.speak(t); }
 static Future<void> stop() async { await tts.stop(); last=""; }
}

// --- LIVE DOT ---
class LiveDot{StreamSubscription<Position>? sub; PointAnnotationManager? mgr; PointAnnotation? dot; bool tracking=false;
 Future<bool> perm() async { LocationPermission p=await Geolocator.checkPermission(); if(p==LocationPermission.denied) p=await Geolocator.requestPermission(); return p==LocationPermission.always||p==LocationPermission.whileInUse; }
 Future<void> start(MapboxMap map,{required Function(Position) onUpdate,required Function() onOffRoute}) async { if(!await perm()) return; mgr??=await map.annotations.createPointAnnotationManager(); tracking=true;
  sub=Geolocator.getPositionStream(locationSettings:const LocationSettings(accuracy:LocationAccuracy.bestForNavigation,distanceFilter:5)).listen((pos) async {
   if(dot==null){ dot=await mgr?.create(PointAnnotationOptions(geometry:Point(coordinates:Position(pos.longitude,pos.latitude)),textField:"\u{1F69B}",textSize:28.0)); }
   else { dot?.geometry=Point(coordinates:Position(pos.longitude,pos.latitude)); mgr?.update(dot!); }
   await map.easeTo(CameraOptions(center:Point(coordinates:Position(pos.longitude,pos.latitude)),zoom:16.5,bearing:pos.heading,pitch:45),MapAnimationOptions(duration:800));
   onUpdate(pos);
  });
 }
 Future<void> stop() async { await sub?.cancel(); tracking=false; }
}

// --- APP ---
void main() async { WidgetsFlutterBinding.ensureInitialized(); MapboxOptions.setAccessToken(AppConfig.mapboxToken); try{ await AdsService.init(); }catch(_){} runApp(const MilesApp()); }
class MilesApp extends StatelessWidget{const MilesApp({super.key}); @override Widget build(BuildContext c){ return MaterialApp(title:'Miles Africa Nav',debugShowCheckedModeBanner:false,theme:ThemeData(primaryColor:const Color(0xFF0A1931)),home:const HomeMap()); } }
class HomeMap extends StatefulWidget{const HomeMap({super.key}); @override State<HomeMap> createState()=>_HomeState();}
class _HomeState extends State<HomeMap>{
 MapboxMap? map; final fromC=TextEditingController(text:"Johannesburg"); final toC=TextEditingController(text:"Durban");
 TruckProfile truck=TruckProfile.defaultMan(); RouteResult? route; bool nav=false; double speed=0; String status="Ready";
 final dot=LiveDot(); BannerAd? banner; bool bannerLoaded=false;
 @override void initState(){ super.initState(); VoiceService.init(); _loadBanner(); }
 void _loadBanner(){ if(!AdsService.isConfigured) return; final ad=BannerAd(size:AdSize.banner,adUnitId:AdsService.bannerAdUnitId,request:const AdRequest(),listener:BannerAdListener(onAdLoaded:(a){ setState(()=>bannerLoaded=true); })); ad.load(); banner=ad; }
 Future<void> draw() async { setState(()=>status="Finding truck route..."); final r=await RoutingService.getTruckRoutes(from:fromC.text,to:toC.text,truck:truck); if(r.isEmpty){ setState(()=>status="No route found"); return; } setState((){ route=r.first; status="${r.first.distanceKm} km - R${r.first.fuelCost.toInt()} fuel est."; }); await VoiceService.speak("Route ready. ${r.first.distanceKm.toInt()} kilometres to ${toC.text}."); }
 Future<void> startNav() async { if(map==null) return; setState(()=>nav=true); await VoiceService.speak("Navigation started. Drive safe."); await dot.start(map!,onUpdate:(p){ setState(()=>speed=p.speed*3.6); },onOffRoute:() async { await VoiceService.speak("You are off route. Recalculating."); await draw(); }); }
 Future<void> stopNav() async { await dot.stop(); await VoiceService.stop(); setState(()=>nav=false); }
 @override Widget build(BuildContext c){
  return Scaffold(backgroundColor:const Color(0xFF0A1931),appBar:AppBar(title:const Text("Miles Africa Nav"),backgroundColor:const Color(0xFF0A1931),foregroundColor:Colors.white,actions:[TextButton(onPressed:(){ showDialog(context:c,builder:(_)=>AlertDialog(title:const Text("GO PRO"),content:const Text("PRO R99/month\nFLEET R199/truck/month\nPay with Google Play Billing"),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text("Close"))])); },child:const Text("GO PRO",style:TextStyle(color:Color(0xFFFFB800),fontWeight:FontWeight.bold)))]),
  body:Column(children:[
   Padding(padding:const EdgeInsets.all(10),child:Column(children:[ TextField(controller:fromC,style:const TextStyle(color:Colors.white),decoration:const InputDecoration(labelText:"From",labelStyle:TextStyle(color:Colors.white70),filled:true,fillColor:Colors.white10)), const SizedBox(height:6), TextField(controller:toC,style:const TextStyle(color:Colors.white),decoration:const InputDecoration(labelText:"To",labelStyle:TextStyle(color:Colors.white70),filled:true,fillColor:Colors.white10)), const SizedBox(height:8), Row(children:[ Expanded(child:ElevatedButton(onPressed:draw,style:ElevatedButton.styleFrom(backgroundColor:const Color(0xFFFFB800),foregroundColor:Colors.black),child:const Text("DRAW ROUTE"))), const SizedBox(width:8), Expanded(child:ElevatedButton(onPressed:nav?stopNav:startNav,style:ElevatedButton.styleFrom(backgroundColor:nav?Colors.red:Colors.green,foregroundColor:Colors.white),child:Text(nav?"STOP NAV":"START NAV")))]), const SizedBox(height:6), Text(status,style:const TextStyle(color:Colors.white)), if(nav) Text("Speed ${speed.toInt()} km/h",style:const TextStyle(color:Color(0xFFFFB800),fontWeight:FontWeight.bold)) ])),
   Expanded(child:MapWidget(onMapCreated:(m){ map=m; },styleUri:MapboxStyles.SATELLITE_STREETS)),
   if(bannerLoaded&&banner!=null) Container(height:50,color:Colors.white,alignment:Alignment.center,child:AdWidget(ad:banner!)),
  ]));
 }
}
