# ARIA's iOS host code: the catalog bridge to the shared Kotlin core,
# Now Playing and remote commands, and the audio session (docs/IOS.md).
# Frameworks/AriaCore.xcframework is built by
#   ./android/gradlew -p native/ios installIosCore
Pod::Spec.new do |s|
  s.name             = 'AriaIOS'
  s.version          = '0.1.0'
  s.summary          = 'ARIA iOS host integration.'
  s.homepage         = 'https://github.com/WorkWithAfridi/ARIA'
  s.license          = { :type => 'Proprietary' }
  s.author           = 'ARIA'
  s.source           = { :path => '.' }
  s.platform         = :ios, '15.0'
  s.swift_version    = '5.0'
  s.source_files     = 'Classes/**/*.swift'
  s.vendored_frameworks = 'Frameworks/AriaCore.xcframework'
  s.frameworks       = 'AVFoundation', 'MediaPlayer', 'UIKit'
  s.dependency 'Flutter'
end
