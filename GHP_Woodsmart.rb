require 'sketchup.rb'
require 'extensions.rb'

module GHP_Woodsmart
  unless file_loaded?(__FILE__)
    ex = SketchupExtension.new('GHP Woodsmart', 'GHP_Woodsmart/main')
    ex.description = 'Smart Built-in Furniture Design and Production System.'
    ex.version     = '1.0.0'
    ex.copyright   = 'GHP Woodsmart © 2026'
    ex.creator     = 'GHP Woodsmart Team'
    Sketchup.register_extension(ex, true)
    file_loaded(__FILE__)
  end
end
