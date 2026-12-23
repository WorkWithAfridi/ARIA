# Stillwave's iOS host code: the catalog bridge to the shared Kotlin core,
# Now Playing and remote commands, and the audio session (docs/IOS.md).
# Frameworks/StillwaveCore.xcframework is built by
#   ./android/gradlew -p native/ios installIosCore
Pod::Spec.new do |s|
  s.name             = 'StillwaveIOS'
  s.version          = '0.1.0'
  s.summary          = 'Stillwave iOS host integration.'
  s.homepage         = 'https://github.com/WorkWithAfridi/Stillwave'
  s.license          = { :type => 'Proprietary' }
  s.author           = 'Stillwave'
  s.source           = { :path => '.' }
  s.platform         = :ios, '15.0'
  s.swift_version    = '5.0'
  s.source_files     = 'Classes/**/*.swift'
  s.vendored_frameworks = 'Frameworks/StillwaveCore.xcframework'
  s.frameworks       = 'AVFoundation', 'MediaPlayer', 'UIKit'
  s.dependency 'Flutter'
end
