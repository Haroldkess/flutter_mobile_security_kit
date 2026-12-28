Pod::Spec.new do |s|
  s.name = 'flutter_mobile_security_kit'
  s.version = '0.2.0-beta.2'
  s.summary = 'Flutter session security and app switcher privacy.'
  s.homepage = 'https://github.com/Haroldkess/flutter_mobile_security_kit'
  s.license = { :type => 'Apache-2.0', :file => '../LICENSE' }
  s.author = 'Harold Osuji'
  s.source = { :path => '.' }
  s.source_files = 'flutter_mobile_security_kit/Sources/flutter_mobile_security_kit/*.swift'
  s.dependency 'Flutter'
  s.platform = :ios, '15.0'
  s.swift_version = '5.0'
  s.resource_bundles = {'flutter_mobile_security_kit_privacy' => ['flutter_mobile_security_kit/Sources/flutter_mobile_security_kit/PrivacyInfo.xcprivacy']}
end
