// End-to-end run of the app against the local Firebase emulators.
// Walks through every role and takes the screenshots used in the README.
// Run by .github/workflows/screenshots.yml.
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:integration_test/integration_test.dart';
import 'package:roofinity/firebase_options.dart';
import 'package:roofinity/main.dart';
import 'package:roofinity/utils/image_authenticity_service.dart';

const _host = '10.0.2.2'; // the machine that runs the Android emulator

/// Returns prepared files instead of opening the system gallery.
class _FakeImagePicker extends ImagePickerPlatform {
  List<XFile> images = [];

  @override
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) async =>
      images;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async =>
      images.first;
}

Future<File> _download(String name) async {
  final client = HttpClient();
  final request = await client.getUrl(Uri.parse('http://$_host:8000/$name'));
  final response = await request.close();
  expect(response.statusCode, 200, reason: name);
  final file = File('${Directory.systemTemp.path}/$name');
  await response.pipe(file.openWrite());
  client.close();
  return file;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final picker = _FakeImagePicker();

  setUpAll(() async {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    FirebaseFirestore.instance.useFirestoreEmulator(_host, 8080);
    await FirebaseAuth.instance.useAuthEmulator(_host, 9099);
    ImagePickerPlatform.instance = picker;
  });

  // Streams and spinners never "settle", so pump for a fixed time.
  Future<void> wait(WidgetTester tester, [int seconds = 3]) async {
    for (var i = 0; i < seconds * 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> waitFor(WidgetTester tester, Finder finder, {int seconds = 60}) async {
    for (var i = 0; i < seconds * 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (finder.evaluate().isNotEmpty) return;
    }
    fail('Timed out waiting for $finder');
  }

  Future<void> hideKeyboard(WidgetTester tester) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await wait(tester, 1);
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await wait(tester, 2);
    await binding.takeScreenshot(name);
  }

  Finder field(String hint) =>
      find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == hint);

  Finder tab(String label) => find.descendant(
        of: find.byType(BottomNavigationBar),
        matching: find.text(label),
      );

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(tab(label).last);
    await wait(tester, 4);
  }

  Future<void> start(WidgetTester tester) async {
    await FirebaseAuth.instance.signOut();
    await tester.pumpWidget(RoofinityApp(key: UniqueKey()));
    await waitFor(tester, find.text('Create Account'));
    await binding.convertFlutterSurfaceToImage();
    await wait(tester, 1);
  }

  Future<void> login(WidgetTester tester, String email, String homeTab) async {
    await start(tester);
    await tester.enterText(field('Email'), email);
    await tester.enterText(field('Password'), 'demo1234');
    await hideKeyboard(tester);
    await tester.tap(find.byType(ElevatedButton).first);
    await waitFor(tester, tab(homeTab));
    await wait(tester, 10); // network images
  }

  testWidgets('sign in and sign up screens', (tester) async {
    await start(tester);
    await shot(tester, 'login');
    await tester.tap(find.text('Create Account'));
    await waitFor(tester, find.text('Create Your Account'));
    await shot(tester, 'signup');
  });

  testWidgets('an agent AKRA ID cannot be used twice', (tester) async {
    await start(tester);
    await tester.tap(find.text('Create Account'));
    await waitFor(tester, find.text('Create Your Account'));
    await tester.tap(find.text('Buyer').last);
    await wait(tester, 1);
    await tester.tap(find.text('Agent').last);
    await wait(tester, 1);
    await tester.enterText(field('Full Name'), 'Second Agent');
    await tester.enterText(field('Email'), 'second@demo.test');
    await tester.enterText(field('Password'), 'demo1234');
    await tester.enterText(field('Enter your 6-digit AKRA ID'), '100200');
    await hideKeyboard(tester);
    final button = find.byType(ElevatedButton).first;
    await tester.ensureVisible(button);
    await tester.tap(button);
    await waitFor(tester, find.text('This AKRA ID is already in use. Please try another.'));
    expect(FirebaseAuth.instance.currentUser, isNull);
  });

  testWidgets('buyer', (tester) async {
    await login(tester, 'buyer@demo.test', 'Favorites');
    await waitFor(tester, find.text('AI Verified Images'));
    await shot(tester, 'buyer_home');

    await openTab(tester, 'Favorites');
    await wait(tester, 6);
    await shot(tester, 'buyer_favorites');

    await openTab(tester, 'Chats');
    await waitFor(tester, find.text('Demo Agent'));
    await tester.tap(find.text('Demo Agent').first);
    await waitFor(tester, find.text('Great, see you on Saturday at 4 pm.'));
    await shot(tester, 'chat');
    await tester.pageBack();
    await wait(tester);

    await openTab(tester, 'Home');
    await wait(tester, 4);
    final ad = find.text('Modern Villa with Pool, DHA Phase 8');
    await tester.scrollUntilVisible(ad, 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(ad);
    await waitFor(tester, find.textContaining('Sold by'));
    await wait(tester, 6);
    await shot(tester, 'property_details');
    await tester.pageBack();
    await wait(tester);

    await tester.tap(find.byType(FloatingActionButton));
    await waitFor(tester, field('Ask a question...'));
    await tester.enterText(
      field('Ask a question...'),
      'What is the first step in buying a home?',
    );
    await tester.tap(find.byIcon(Icons.send));
    await wait(tester);
    await hideKeyboard(tester);
    await shot(tester, 'faq_assistant');
  });

  testWidgets('agent: real photos pass, an AI-generated photo is blocked', (tester) async {
    final real = [await _download('real1.jpg'), await _download('real2.jpg')];
    final fake = await _download('ai_generated_house.jpg');

    // The shipped model, running on the device.
    final ok = await ImageAuthenticityService.instance.checkImages(real);
    expect(ok.verdict, AuthenticityVerdict.authentic);
    final bad = await ImageAuthenticityService.instance.checkImages([...real, fake]);
    expect(bad.verdict, AuthenticityVerdict.fake);
    expect(bad.flaggedIndexes, [2]);

    await login(tester, 'agent@demo.test', 'My Ads');
    await shot(tester, 'agent_ads');

    await openTab(tester, 'Upload Ad');
    await tester.enterText(field('Ad Title'), 'Victorian House with Garden');
    await tester.enterText(field('Price (PKR)'), '55000000');
    await tester.enterText(
      field('Property Description'),
      'Spacious house with a wide porch, garden and parking for two cars.',
    );
    await hideKeyboard(tester);
    picker.images = [...real, fake].map((f) => XFile(f.path)).toList();
    await tester.tap(find.text('Select Images'));
    await waitFor(tester, find.text('3 selected (min 3)'));
    await wait(tester, 3);
    await shot(tester, 'agent_upload');

    final slip = find.text('Select Slip');
    await tester.ensureVisible(slip);
    await tester.tap(slip);
    await wait(tester, 3);
    final upload = find.text('Upload Ad');
    final button = find.ancestor(of: upload, matching: find.byType(ElevatedButton));
    await tester.ensureVisible(button.first);
    await wait(tester, 1);
    await tester.tap(button.first);
    await waitFor(tester, find.text('Image Authenticity Check Failed'));
    await shot(tester, 'ai_block');

    // Nothing was saved.
    final ads = await FirebaseFirestore.instance
        .collection('ads')
        .where('sellerId', isEqualTo: FirebaseAuth.instance.currentUser!.uid)
        .get();
    expect(ads.docs.where((d) => d['title'] == 'Victorian House with Garden'), isEmpty);
  });

  testWidgets('admin approves an ad', (tester) async {
    await login(tester, 'admin@roofinity.com', 'Verify Ads');
    await shot(tester, 'admin_live_ads');
    await openTab(tester, 'Verify Ads');
    await waitFor(tester, find.text('Luxury Bungalow, PECHS'));
    await wait(tester, 8);
    await shot(tester, 'admin_review');

    final approve = find.text('Approve');
    await tester.ensureVisible(approve.first);
    await wait(tester, 1);
    await tester.tap(approve.first);
    await waitFor(tester, find.text('No pending ads.'));
    final ad = await FirebaseFirestore.instance.doc('ads/ad9').get();
    expect(ad['paymentStatus'], 'Approved');
  });
}
