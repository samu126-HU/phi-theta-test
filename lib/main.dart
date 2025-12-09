import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'dart:math' as math;
import 'dart:async';

void main() {
  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Phi Theta Calculator',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      home: const PhonePoseScreen(),
    );
  }
}

class PhonePoseScreen extends StatefulWidget {
  const PhonePoseScreen({super.key});

  @override
  State<PhonePoseScreen> createState() => _PhonePoseScreenState();
}

class _PhonePoseScreenState extends State<PhonePoseScreen> {
  double _phi = 0.0; // Rotation around Y axis
  double _theta = 0.0; // Rotation around X axis
  StreamSubscription<AccelerometerEvent>? _accelerometerSubscription;
  
  // Low-pass filter alpha (0-1, lower = smoother but slower response)
  static const double _alpha = 0.08;
  
  // Track phi changes for stability detection
  List<double> _recentPhiValues = [];
  static const int _stabilityWindowSize = 10;
  static const double _maxPhiVariance = 15.0; // degrees

  @override
  void initState() {
    super.initState();
    _startListening();
  }

  void _startListening() {
    _accelerometerSubscription = accelerometerEventStream().listen((AccelerometerEvent event) {
      setState(() {
        // Use spherical coordinate conversion like lbalance
        // Calculate magnitude
        double r = math.sqrt(event.x * event.x + event.y * event.y + event.z * event.z);
        
        if (r != 0.0) {
          // Phi: azimuthal angle in xy-plane from x-axis (range: -180 to 180)
          double newPhi = math.atan2(event.y, event.x) * 180 / math.pi;
          
          // Theta: polar angle from z-axis (range: 0 to 180)
          double newTheta = math.acos(event.z / r) * 180 / math.pi;
          
          // Apply low-pass filter to smooth the values
          _theta = _theta + _alpha * (newTheta - _theta);
          _phi = _phi + _alpha * (newPhi - _phi);
          
          // Track phi for stability detection
          _recentPhiValues.add(_phi);
          if (_recentPhiValues.length > _stabilityWindowSize) {
            _recentPhiValues.removeAt(0);
          }
        }
      });
    });
  }

  @override
  void dispose() {
    _accelerometerSubscription?.cancel();
    super.dispose();
  }

  bool get isPhoneInHand {
    // Stricter criteria: theta between 5-90, phi between 60-120
    if (_theta < 5 || _theta > 90) return false;
    if (_phi < 60 || _phi > 120) return false;
    
    // Check if phi is stable (not changing erratically)
    if (_recentPhiValues.length < _stabilityWindowSize) return false;
    
    double minPhi = _recentPhiValues.reduce(math.min);
    double maxPhi = _recentPhiValues.reduce(math.max);
    double variance = maxPhi - minPhi;
    
    return variance <= _maxPhiVariance;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Phone Pose Tracker'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: Column(
        children: [
          Expanded(
            flex: 3,
            child: Center(
              child: CustomPaint(
                size: const Size(300, 300),
                painter: Phone3DPainter(phi: _phi, theta: _theta),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Container(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Phi: ${_phi.toStringAsFixed(1)}°',
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Theta: ${_theta.toStringAsFixed(1)}°',
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 30),
                  if (isPhoneInHand)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
                      decoration: BoxDecoration(
                        color: Colors.green,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'PHONE IN HAND',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class Phone3DPainter extends CustomPainter {
  final double phi;
  final double theta;

  Phone3DPainter({required this.phi, required this.theta});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // Phone dimensions
    const phoneWidth = 70.0;
    const phoneHeight = 140.0;
    const phoneDepth = 8.0;

    // Convert angles to radians, with theta offset by 90 degrees
    final phiRad = (phi - 90) * math.pi / 180;
    final thetaRad = (theta - 90) * math.pi / 180;

    // Helper function to rotate a 3D point
    Offset rotateAndProject(double x, double y, double z) {
      // Rotate around Y axis (phi)
      double x1 = x * math.cos(phiRad) + z * math.sin(phiRad);
      double y1 = y;
      double z1 = -x * math.sin(phiRad) + z * math.cos(phiRad);

      // Rotate around X axis (theta) - negated to fix mirroring
      double x2 = x1;
      double y2 = y1 * math.cos(-thetaRad) - z1 * math.sin(-thetaRad);
      double z2 = y1 * math.sin(-thetaRad) + z1 * math.cos(-thetaRad);

      // Perspective projection
      const distance = 500.0;
      final scale = distance / (distance - z2);
      
      return Offset(
        center.dx + x2 * scale,
        center.dy + y2 * scale,
      );
    }

    // Define 8 corners of the phone
    final corners = [
      [-phoneWidth / 2, -phoneHeight / 2, -phoneDepth / 2], // 0: back-top-left
      [phoneWidth / 2, -phoneHeight / 2, -phoneDepth / 2],  // 1: back-top-right
      [phoneWidth / 2, phoneHeight / 2, -phoneDepth / 2],   // 2: back-bottom-right
      [-phoneWidth / 2, phoneHeight / 2, -phoneDepth / 2],  // 3: back-bottom-left
      [-phoneWidth / 2, -phoneHeight / 2, phoneDepth / 2],  // 4: front-top-left
      [phoneWidth / 2, -phoneHeight / 2, phoneDepth / 2],   // 5: front-top-right
      [phoneWidth / 2, phoneHeight / 2, phoneDepth / 2],    // 6: front-bottom-right
      [-phoneWidth / 2, phoneHeight / 2, phoneDepth / 2],   // 7: front-bottom-left
    ];

    // Rotate all corners
    final rotatedCorners = corners.map((corner) {
      return rotateAndProject(corner[0], corner[1], corner[2]);
    }).toList();

    // Define faces with depths for sorting
    List<Map<String, dynamic>> faces = [
      {'points': [0, 1, 2, 3], 'type': 'back'},
      {'points': [4, 5, 6, 7], 'type': 'front'},
      {'points': [0, 1, 5, 4], 'type': 'top'},
      {'points': [2, 3, 7, 6], 'type': 'bottom'},
      {'points': [0, 3, 7, 4], 'type': 'left'},
      {'points': [1, 2, 6, 5], 'type': 'right'},
    ];

    // Calculate depths
    for (var face in faces) {
      final points = face['points'] as List<int>;
      double avgZ = 0;
      for (var i in points) {
        double x = corners[i][0];
        double y = corners[i][1];
        double z = corners[i][2];
        
        double z1 = -x * math.sin(phiRad) + z * math.cos(phiRad);
        double z2 = y * math.sin(-thetaRad) + z1 * math.cos(-thetaRad);
        avgZ += z2;
      }
      face['depth'] = avgZ / points.length;
    }

    // Sort by depth (back to front)
    faces.sort((a, b) => (a['depth'] as double).compareTo(b['depth'] as double));

    // Draw each face
    for (var face in faces) {
      final points = face['points'] as List<int>;
      final type = face['type'] as String;
      
      final path = Path();
      path.moveTo(rotatedCorners[points[0]].dx, rotatedCorners[points[0]].dy);
      for (int i = 1; i < points.length; i++) {
        path.lineTo(rotatedCorners[points[i]].dx, rotatedCorners[points[i]].dy);
      }
      path.close();

      final paint = Paint()..style = PaintingStyle.fill;
      
      // Color faces
      if (type == 'front') {
        paint.color = Colors.grey.shade900;
      } else if (type == 'back') {
        paint.color = Colors.grey.shade700;
      } else {
        paint.color = Colors.grey.shade800;
      }
      
      canvas.drawPath(path, paint);
      
      // Draw edges
      final edgePaint = Paint()
        ..style = PaintingStyle.stroke
        ..color = Colors.black
        ..strokeWidth = 1.5;
      canvas.drawPath(path, edgePaint);

      // Add selfie camera dot on front face (top center)
      if (type == 'front') {
        final cameraPos = rotateAndProject(
          0,
          -phoneHeight / 2 + phoneHeight * 0.08,
          phoneDepth / 2,
        );
        
        final cameraPaint = Paint()
          ..color = Colors.black
          ..style = PaintingStyle.fill;
        canvas.drawCircle(cameraPos, 3, cameraPaint);
      }

      // Add 3 buttons on right side
      if (type == 'right') {
        final buttonPaint = Paint()
          ..color = Colors.grey.shade600
          ..style = PaintingStyle.fill;
        
        // Three buttons vertically aligned on right side
        for (int i = -1; i <= 1; i++) {
          final button1 = rotateAndProject(phoneWidth / 2, i * 20.0 - 7.5, 0);
          final button2 = rotateAndProject(phoneWidth / 2, i * 20.0 + 7.5, 0);
          
          final buttonPath = Path();
          buttonPath.moveTo(button1.dx - 1.5, button1.dy);
          buttonPath.lineTo(button1.dx + 1.5, button1.dy);
          buttonPath.lineTo(button2.dx + 1.5, button2.dy);
          buttonPath.lineTo(button2.dx - 1.5, button2.dy);
          buttonPath.close();
          
          canvas.drawPath(buttonPath, buttonPaint);
        }
      }

      // Add back camera (black box)
      if (type == 'back') {
        // Camera module corners
        final camCorners = [
          rotateAndProject(phoneWidth / 2 - phoneWidth * 0.25 - 12.5, -phoneHeight / 2 + phoneHeight * 0.15 - 17.5, -phoneDepth / 2),
          rotateAndProject(phoneWidth / 2 - phoneWidth * 0.25 + 12.5, -phoneHeight / 2 + phoneHeight * 0.15 - 17.5, -phoneDepth / 2),
          rotateAndProject(phoneWidth / 2 - phoneWidth * 0.25 + 12.5, -phoneHeight / 2 + phoneHeight * 0.15 + 17.5, -phoneDepth / 2),
          rotateAndProject(phoneWidth / 2 - phoneWidth * 0.25 - 12.5, -phoneHeight / 2 + phoneHeight * 0.15 + 17.5, -phoneDepth / 2),
        ];
        
        final cameraPaint = Paint()
          ..color = Colors.black
          ..style = PaintingStyle.fill;
        
        final cameraPath = Path();
        cameraPath.moveTo(camCorners[0].dx, camCorners[0].dy);
        cameraPath.lineTo(camCorners[1].dx, camCorners[1].dy);
        cameraPath.lineTo(camCorners[2].dx, camCorners[2].dy);
        cameraPath.lineTo(camCorners[3].dx, camCorners[3].dy);
        cameraPath.close();
        
        canvas.drawPath(cameraPath, cameraPaint);
        
        // Camera lens circles
        final lens1 = rotateAndProject(phoneWidth / 2 - phoneWidth * 0.25, -phoneHeight / 2 + phoneHeight * 0.15 - 8, -phoneDepth / 2);
        final lens2 = rotateAndProject(phoneWidth / 2 - phoneWidth * 0.25, -phoneHeight / 2 + phoneHeight * 0.15 + 8, -phoneDepth / 2);
        
        canvas.drawCircle(lens1, 6, cameraPaint);
        canvas.drawCircle(lens2, 5, cameraPaint);
      }
    }
  }

  @override
  bool shouldRepaint(Phone3DPainter oldDelegate) {
    return oldDelegate.phi != phi || oldDelegate.theta != theta;
  }
}
