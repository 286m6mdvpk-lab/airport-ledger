Pod::Spec.new do |s|
  s.name         = 'onnxruntime-c'
  s.version      = '1.26.0'
  s.authors      = { 'ONNX Runtime' => 'onnxruntime@microsoft.com' }
  s.license      = { :type => 'MIT', :file => 'LICENSE' }
  s.homepage     = 'https://github.com/microsoft/onnxruntime'
  s.summary      = 'ONNX Runtime C/C++ Pod for iOS.'
  s.description  = 'Pinned release archive used because the legacy pod source domain is retired.'
  s.source       = {
    :http => 'https://github.com/Nikita-sud/onnxruntime/releases/download/v1.26.0/pod-archive-onnxruntime-c-1.26.0.zip',
    :sha256 => 'f203065aa143767c5a0373895dc2d0594339deb142f0eb8e24d9eecc8b793373'
  }
  s.platform     = :ios, '15.1'
  s.vendored_frameworks = 'onnxruntime.xcframework'
  s.static_framework = true
  s.weak_frameworks = 'CoreML'
  s.source_files = 'Headers/*.h'
  s.preserve_paths = 'LICENSE'
  s.libraries = 'c++'
  s.pod_target_xcconfig = {
    'OTHER_CPLUSPLUSFLAGS' => '-fvisibility=hidden -fvisibility-inlines-hidden'
  }
end
