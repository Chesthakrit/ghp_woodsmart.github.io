require 'sketchup.rb'
require 'extensions.rb'

module GHP_Woodsmart
  # Add the current directory to the load path so required files can be found
  # when loaded via a proxy loader
  params = File.dirname(__FILE__)
  $LOAD_PATH.unshift(params) unless $LOAD_PATH.include?(params)

  unless file_loaded?(__FILE__)
    ex = SketchupExtension.new('GHP Woodsmart', 'GHP_Woodsmart/src/design/main')
    ex.description = 'Smart Built-in Furniture Design and Production System.'
    ex.version     = '1.0.0'
    ex.copyright   = 'GHP Woodsmart © 2026'
    ex.creator     = 'GHP Woodsmart Team'
    Sketchup.register_extension(ex, true)
    file_loaded(__FILE__)
  end
end
