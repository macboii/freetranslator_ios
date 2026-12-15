platform :ios, '18.0'
project 'ZeroTranslator.xcodeproj'

# Only third-party dependency (CLAUDE.md). ML Kit is used solely inside MLKitTranslationEngine.
target 'ZeroTranslator' do
  use_frameworks! :linkage => :static
  pod 'GoogleMLKit/Translate', '~> 9.0'
  # Unit tests run inside the app; on a device they must see the ML Kit modules the app imports.
  target 'ZeroTranslatorTests' do
    inherit! :search_paths
  end
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      # Pods ship deployment targets below Xcode 27's minimum (15.0).
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '18.0'
      # Source pods build fine for arm64 simulators; only ML Kit's binaries lack that slice.
      config.build_settings.delete('EXCLUDED_ARCHS[sdk=iphonesimulator*]')
    end
  end
  # Simulator builds link everything except the ML Kit binaries (no arm64-simulator slice);
  # app code compiles ML Kit out with `#if !targetEnvironment(simulator)` (docs/spikes/S2 §4).
  mlkit = ['MLKitCommon', 'MLKitNaturalLanguage', 'MLKitTranslate']
  installer.aggregate_targets.each do |aggregate|
    aggregate.xcconfigs.each_key do |config_name|
      path = aggregate.xcconfig_path(config_name)
      lines = File.read(path).lines.reject { |l| l.start_with?('EXCLUDED_ARCHS') }
      ldflags = lines.find { |l| l.start_with?('OTHER_LDFLAGS =') }
      if ldflags
        sim = mlkit.reduce(ldflags) { |acc, name| acc.sub(%Q( -framework "#{name}"), '') }
        # No $(inherited) here: in the same xcconfig it would pull the unconditional flags back in.
        lines << sim.sub('OTHER_LDFLAGS = $(inherited)', 'OTHER_LDFLAGS[sdk=iphonesimulator*] =')
      end
      File.write(path, lines.join)
    end
  end
end
