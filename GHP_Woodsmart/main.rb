require 'sketchup.rb'

module GHP_Woodsmart
  # Load main modules
  require_relative 'config'
  
  # Load feature modules
  require_relative 'src/common/utils'
  require_relative 'src/design/main'
  require_relative 'src/fitting/main'
  require_relative 'src/nesting/main'
  require_relative 'src/gcode/main'
  require_relative 'src/bom/main'
  require_relative 'src/scrap/main'
  require_relative 'src/label/main'
  require_relative 'src/edge_banding/main'

  # Creates menu and toolbar
  unless file_loaded?(__FILE__)
    menu = UI.menu('Plugins').add_submenu('GHP Woodsmart')
    
    # Main Dashboard
    menu.add_item('Dashboard') {
      self.show_dashboard
    }
    
    # Settings
    menu.add_item('Settings') {
      self.show_settings
    }

    file_loaded(__FILE__)
  end

  def self.show_dashboard
    puts "Opening Dashboard..."
    # TODO: Open HtmlDialog for Dashboard
  end

  def self.show_settings
    puts "Opening Settings..."
    GHP_Woodsmart::Config.show_dialog
    # TODO: Open HtmlDialog for Settings
  end
end
