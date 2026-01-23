require_relative '../common/utils'
require_relative 'settings'
require_relative 'refbox'
require_relative 'pointer_tool'
require_relative 'resize_tools'
require_relative '../ui/properties_refbox'
require_relative 'V_panel'

module GHP_Woodsmart
  module Design
    def self.create_cabinet
      model = Sketchup.active_model
      
      # รับค่า Input (w, h, d)
      prompts = ["Width (mm)", "Height (mm)", "Depth (mm)"]
      defaults = [700.0, 1000.0, 500.0]
      input = ::UI.inputbox(prompts, defaults, "Create Ref Box")
      
      return unless input # ยกเลิกถ้ากด Cancel

      width = input[0].mm
      height = input[1].mm
      depth = input[2].mm
      
      model.start_operation('Create Ref Box', true)
      
      # สร้าง Object Cabinet และวาดเส้นโครงร่าง (Ref Box)
      cabinet = Cabinet.new(width, height, depth)
      cabinet.draw_wireframe(model.active_entities)
      
      model.commit_operation
    end

    unless file_loaded?(__FILE__)
      menu = ::UI.menu('Plugins').add_submenu('GHP Woodsmart')
      menu.add_item('Create Cabinet RefBox') {
        self.create_cabinet
      }
      menu.add_item('Create V-Panel') {
        self.create_v_panel
      }
      menu.add_item('Inspect Planes (Pointer)') {
        Sketchup.active_model.select_tool(GHP_Woodsmart::Design::PointerTool.new)
      }
      menu.add_item('RefBox Properties UI') {
        GHP_Woodsmart::UI::PropertiesRefBox.show_dialog
      }
      
      # เพิ่ม Context Menu (คลิกขวา)
      ::UI.add_context_menu_handler do |context_menu|
        selection = Sketchup.active_model.selection
        if selection.length == 1 && selection.first.is_a?(Sketchup::Group) && selection.first.name.start_with?("Ref Box")
          context_menu.add_item("GHP: Resize Cabinet") {
            GHP_Woodsmart::Design::ResizeTools.resize_cabinet
          }
          context_menu.add_item("GHP: Properties") {
            GHP_Woodsmart::UI::PropertiesRefBox.show_dialog
          }
        end
      end
      
      file_loaded(__FILE__)
    end
  end
end