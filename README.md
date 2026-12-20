# PocketCAD 2D Viewer (Flutter 모바일 앱 프로젝트)

방금 테스트하신 **PocketCAD 2D 뷰어** 화면과 기능(돋보기 스냅 측정, 거리·면적·각도 개별 목록 및 합산, 레이어 탭해서 끄기, 실행취소·다시실행, CTB/가로·세로 PDF·이미지 미리보기, 7개 언어)을 그대로 담은 Flutter 모바일 앱 스타터 패키지입니다.

## 포함된 파일
- `pubspec.yaml` — Flutter 패키지 설정 (`webview_flutter`)
- `lib/main.dart` — 다크 상태바·세이프에어리어 적용된 전체화면 뷰어 앱 진입점
- `assets/web/index.html` — 테스트 완료된 2D CAD 뷰어 본체

## Android APK 빌드 방법
1. PC에 Flutter SDK가 설치되어 있는지 확인합니다.
   ```bash
   flutter doctor
   ```
2. 새 프로젝트 플랫폼 폴더(`android/`, `ios/`)를 생성합니다.
   ```bash
   flutter create pocketcad_2d_viewer
   ```
3. 압축을 푼 `pubspec.yaml`, `lib/main.dart`, `assets/web/index.html` 파일을 `pocketcad_2d_viewer` 폴더에 덮어씁니다.
4. 패키지 설치 후 실행 또는 APK 빌드를 진행합니다.
   ```bash
   cd pocketcad_2d_viewer
   flutter pub get
   flutter run          # 연결된 폰/에뮬레이터에서 실행
   flutter build apk    # 설치용 APK 생성 (build/app/outputs/flutter-apk/app-release.apk)
   ```

## iOS 앱 빌드 방법 (macOS + Xcode 필요)
```bash
flutter build ios
```
생성된 `ios/Runner.xcworkspace`를 Xcode로 열어 서명(Signing) 후 기기에 설치하거나 TestFlight/App Store에 업로드합니다.

## 다음 확장 추천
- **실제 DXF 도면 열기:** `file_picker` 패키지와 JS `dxf-parser`를 연결하면 기기 내 `.dxf` 파일을 바로 열 수 있습니다.
- **네이티브 갤러리 저장/공유:** Android/iOS에서 PDF·PNG 다운로드 및 공유 시트를 네이티브로 연결하려면 `image_gallery_saver` 또는 `share_plus`와 JavaScriptChannel 브리지를 추가하면 됩니다.
