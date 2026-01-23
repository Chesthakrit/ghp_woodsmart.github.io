require 'json'

module GHP_Woodsmart
  module UI
    module PropertiesRefBox
      @dialog = nil

      def self.show_dialog
        if @dialog && @dialog.visible?
          @dialog.bring_to_front
        else
          create_dialog
        end
        
        # โหลดข้อมูลเริ่มต้น
        load_selection_data
      end

      def self.create_dialog
        # Path นี้จะถูกต้องเมื่อไฟล์นี้อยู่ใน src/ui/
        html_path = File.join(File.dirname(__FILE__), '..', '..', 'ui', 'properties_refbox.html')
        
        @dialog = ::UI::HtmlDialog.new({
          :dialog_title => "RefBox Properties",
          :preferences_key => "GHP_RefBox_Properties",
          :scrollable => false,
          :resizable => true,
          :width => 300,
          :height => 450,
          :style => ::UI::HtmlDialog::STYLE_DIALOG
        })

        @dialog.set_file(html_path)
        
        @dialog.add_action_callback("sendMessage") do |action_context, action, data|
          case action
          when 'ready'
            load_selection_data
          when 'apply_changes'
            apply_changes(data)
          when 'close'
            @dialog.close
          end
        end

        @dialog.center
        @dialog.show
      end

      def self.load_selection_data
        return unless @dialog
        
        model = Sketchup.active_model
        selection = model.selection
        
        if selection.length == 1 && selection.first.is_a?(Sketchup::Group) && selection.first.name.start_with?("Ref Box")
          group = selection.first
          # ดึงขนาดจาก Attribute ที่เก็บไว้ (หรือ BoundingBox)
          data = GHP_Woodsmart::Utils::Attributes.get_part_data(group)
          
          payload = {
            :width => data[:width].to_f.to_mm,
            :height => data[:height].to_f.to_mm,
            :depth => data[:depth].to_f.to_mm
          }
          @dialog.execute_script("updateUI(#{payload.to_json})")
        else
          @dialog.execute_script("clearUI()")
        end
      end

      def self.apply_changes(data)
        model = Sketchup.active_model
        selection = model.selection
        
        return unless selection.length == 1 && selection.first.is_a?(Sketchup::Group)
        group = selection.first
        
        w = data['width'].to_f.mm
        h = data['height'].to_f.mm
        d = data['depth'].to_f.mm
        
        model.start_operation('Update RefBox', true)
        
        if defined?(GHP_Woodsmart::Design::Cabinet)
          cabinet = GHP_Woodsmart::Design::Cabinet.new(w, h, d)
          # ใช้ update_geometry เพื่อแก้ไข Group เดิมโดยตรง
          cabinet.update_geometry(group)
        end
        
        model.commit_operation
      end
    end
  end
end