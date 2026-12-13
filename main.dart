import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';

void main() => runApp(const MilesApp());

class MilesApp extends StatelessWidget {
  const MilesApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Miles Africa Nav',
      theme: ThemeData(primarySwatch: Colors.orange, useMaterial3: true),
      home: const HomeMap(),
    );
  }
}

class HomeMap extends StatefulWidget {
  const HomeMap({super.key});
  @override
  State<HomeMap> createState() => _HomeMapState();
}

class _HomeMapState extends State<HomeMap> {
  String vehicle = 'Truck 30 Ton';
  String from = 'Johannesburg';
  String to = 'Durban';
  LatLng center = const LatLng(-26.2041, 28.0473);
  List<LatLng> route = const [LatLng(-26.2041, 28.0473), LatLng(-28.0, 29.5), LatLng(-29.8587, 31.0218)];
  final needs = [
    ['Fuel', 'Fuel stop'],
    ['Food', 'Food'],
    ['Rest', 'Safe rest'],
    ['Toilet', 'Toilet'],
    ['Mechanic', 'Mechanic'],
    ['Police', 'Police'],
    ['Hospital', 'Hospital'],
    ['Water', 'Water'],
  ];
  Future<void> _myLocation() async {
    try {
      LocationPermission p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      final pos = await Geolocator.getCurrentPosition();
      setState(() => center = LatLng(pos.latitude, pos.longitude));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Turn on location and try again')));
    }
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Miles Africa Nav'), backgroundColor: Colors.orange),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Column(children: [
            DropdownButton<String>(value: vehicle, isExpanded: true, items: const [
              DropdownMenuItem(value: 'Truck 30 Ton', child: Text('Truck 30 Ton')),
              DropdownMenuItem(value: 'Truck 28 Ton Trailer', child: Text('Truck 28 Ton Trailer')),
              DropdownMenuItem(value: 'Car', child: Text('Car')),
              DropdownMenuItem(value: 'Bakkie', child: Text('Bakkie')),
            ], onChanged: (v) => setState(() => vehicle = v!)),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: ElevatedButton(onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Best route for $vehicle: $from -> $to. Checks fuel + rest stops.')));
            }, child: const Text('FIND BEST ROUTE'))),
          ]),
        ),
        Expanded(child: FlutterMap(
          options: MapOptions(initialCenter: center, initialZoom: 6),
          children: [
            TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.milesafrica.nav'),
            PolylineLayer(polylines: [Polyline(points: route, color: Colors.blue, strokeWidth: 5)]),
            MarkerLayer(markers: [Marker(point: center, width: 40, height: 40, child: const Icon(Icons.local_shipping, color: Colors.orange, size: 40))]),
          ],
        )),
        SizedBox(height: 90, child: ListView(scrollDirection: Axis.horizontal, children: needs.map((n) => Padding(padding: const EdgeInsets.all(6), child: InkWell(onTap: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Looking for ${n[0]} near your route - $vehicle'))), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(n[0], style: const TextStyle(fontWeight: FontWeight.bold)), Text(n[1])])))).toList())),
      ]),
      floatingActionButton: FloatingActionButton(onPressed: _myLocation, child: const Icon(Icons.my_location)),
    );
  }
}
