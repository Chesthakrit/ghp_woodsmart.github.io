module GHP_Woodsmart
  module Design
    module ResizeTools
      def self.resize_cabinet
        # เรียกใช้เครื่องมือ ResizeTool แทนการใช้ InputBox
        Sketchup.active_model.select_tool(ResizeTool.new)
      end

      class ResizeTool
        def activate
          @model = Sketchup.active_model
          
          # เปิด Layer ระนาบเพื่อให้สามารถเลือกด้านได้
          layer = @model.layers["GHP_RefBox_Planes"]
          layer.visible = true if layer
          
          @selection = @model.selection
          @state = :select # สถานะ: :select (เลือกด้าน) หรือ :drag (กำลังลาก)
          @group = nil
          @hover_face_info = nil
          @drag_data = nil
          
          # ตรวจสอบว่ามีการเลือก Ref Box อยู่หรือไม่
          if @selection.length == 1 && @selection.first.is_a?(Sketchup::Group) && @selection.first.name.start_with?("Ref Box")
            @group = @selection.first
            load_current_dims
            Sketchup.status_text = "Select a face to resize along its axis."
          else
            ::UI.messagebox("Please select a Ref Box first.")
            @model.select_tool(nil)
          end
          
          @ip = Sketchup::InputPoint.new
        end
        
        def load_current_dims
          data = GHP_Woodsmart::Utils::Attributes.get_part_data(@group)
          @w = data[:width].to_f
          @h = data[:height].to_f
          @d = data[:depth].to_f
        end

        def onSetCursor
          # 632 = Move Cursor, 0 = Arrow
          cursor = @state == :drag ? 632 : 0 
          ::UI.set_cursor(cursor)
        end

        def deactivate(view)
          # ปิด Layer ระนาบกลับไปซ่อนเหมือนเดิม
          layer = @model.layers["GHP_RefBox_Planes"]
          layer.visible = false if layer
          
          view.invalidate
        end
        
        def onMouseMove(flags, x, y, view)
          @ip.pick(view, x, y)
          
          if @state == :select
            detect_hover_face(x, y, view)
          elsif @state == :drag
            process_drag(x, y, view)
          end
          view.invalidate
        end
        
        def onLButtonDown(flags, x, y, view)
          if @state == :select && @hover_face_info
            start_drag(x, y, view)
          elsif @state == :drag
            commit_resize
          end
        end

        def onCancel(reason, view)
          if @state == :drag
            @state = :select
            @drag_data = nil
            Sketchup.status_text = "Select a face to resize along its axis."
            view.invalidate
          else
            @model.select_tool(nil)
          end
        end
        
        # รองรับการพิมพ์ค่า (VCB)
        def enableVCB?
          return true
        end
        
        def onUserText(text, view)
          return unless @state == :drag
          begin
            val = 0.mm
            # ตรวจสอบว่ามีเครื่องหมาย = นำหน้าหรือไม่
            if text.strip.start_with?('=')
              # กรณีระบุค่าจริง (Absolute) เช่น =900
              val = text.strip[1..-1].to_l
            else
              # กรณีระบุส่วนเพิ่ม (Relative) เช่น 900 (ขยายเพิ่ม 900)
              # นำค่าเริ่มต้นมาบวกกับค่าที่พิมพ์
              val = @drag_data[:start_val] + text.to_l
            end
            
            val = 10.mm if val < 10.mm # ป้องกันไม่ให้ค่าน้อยเกินไป
            update_drag_by_value(val)
            commit_resize
          rescue ArgumentError
            ::UI.beep # แจ้งเตือนถ้าใส่ค่าผิด
          end
        end
        
        def draw(view)
          if @state == :select && @hover_face_info
             # ไฮไลท์ด้านที่เมาส์ชี้
             view.drawing_color = "orange"
             view.line_width = 3
             view.draw(GL_LINE_LOOP, @hover_face_info[:points])
             
             # วาด InputPoint ช่วยเล็ง
             @ip.draw(view) if @ip.valid?
             
          elsif @state == :drag && @drag_data
             # วาดกล่องพรีวิวขนาดใหม่
             draw_preview_box(view)
             
             # วาดเส้น Inference (Snap) แสดงการอ้างอิง
             if @snap_point && @snap_proj_point
               view.drawing_color = "black"
               view.line_stipple = "_" # เส้นประ
               view.draw(GL_LINES, @snap_point, @snap_proj_point)
               view.line_stipple = "" # Reset
             end
             
             # วาด InputPoint
             @ip.draw(view) if @ip.valid?
          end
        end
        
        private
        
        def detect_hover_face(x, y, view)
          ph = view.pick_helper
          ph.do_pick(x, y)
          face = ph.picked_face
          
          @hover_face_info = nil
          return unless face
          
          # ตรวจสอบว่าเป็น Face ของ Group ที่เราเลือกหรือไม่
          path = ph.path_at(0)
          return unless path.include?(@group)
          
          # แปลง Normal เป็น World Coordinate เพื่อเช็คทิศทาง
          t = @group.transformation
          normal = face.normal.transform(t)
          
          info = {}
          
          # ตรวจสอบแกน (X, Y, Z)
          if normal.parallel?([1, 0, 0])
            info[:axis] = :width
            info[:side] = normal.dot([1,0,0]) > 0 ? :right : :left # ขวา หรือ ซ้าย
            info[:label] = "Width (Red X)"
          elsif normal.parallel?([0, 1, 0])
            info[:axis] = :depth
            info[:side] = normal.dot([0,1,0]) > 0 ? :back : :front # หลัง หรือ หน้า (ตามแกน Y)
            info[:label] = "Depth (Green Y)"
          elsif normal.parallel?([0, 0, 1])
            info[:axis] = :height
            info[:side] = normal.dot([0,0,1]) > 0 ? :top : :bottom # บน หรือ ล่าง
            info[:label] = "Height (Blue Z)"
          else
            return # ไม่ใช่ระนาบหลัก
          end
          
          # เก็บจุดสำหรับวาดไฮไลท์
          points = face.outer_loop.vertices.map { |v| v.position.transform(t) }
          info[:points] = points
          info[:center] = face.bounds.center.transform(t)
          
          @hover_face_info = info
        end
        
        def start_drag(x, y, view)
          @state = :drag
          
          # กำหนดเวกเตอร์แกนที่จะลาก
          axis_vec = nil
          case @hover_face_info[:axis]
          when :width then axis_vec = @group.transformation.xaxis
          when :depth then axis_vec = @group.transformation.yaxis
          when :height then axis_vec = @group.transformation.zaxis
          end
          
          start_val = (@hover_face_info[:axis] == :width ? @w : (@hover_face_info[:axis] == :height ? @h : @d))
          
          @drag_data = {
            :axis_vec => axis_vec,
            :start_val => start_val,
            :current_val => start_val,
            :start_point => @hover_face_info[:center]
          }
          
          @snap_point = nil
          @snap_proj_point = nil
          
          Sketchup.vcb_label = @hover_face_info[:label]
          Sketchup.vcb_value = start_val
          Sketchup.status_text = "Drag to resize or type exact value."
        end
        
        def process_drag(x, y, view)
          # ใช้ InputPoint เพื่อรองรับการ Snap
          target_point = nil
          
          if @ip.valid? && @ip.display?
            target_point = @ip.position
          else
            # ถ้าไม่มีการ Snap (ลากในที่ว่าง) ให้ใช้ Ray หาจุดบนแกน
            ray = view.pickray(x, y)
            line_axis = [@drag_data[:start_point], @drag_data[:axis_vec]]
            pt_on_axis, _ = Geom.closest_points(line_axis, ray)
            target_point = pt_on_axis
          end

          # Project จุดเป้าหมายลงบนแกนการลาก
          line = [@drag_data[:start_point], @drag_data[:axis_vec]]
          pt_on_line = target_point.project_to_line(line)
          
          # เก็บข้อมูลสำหรับวาดเส้น Inference
          @snap_point = target_point
          @snap_proj_point = pt_on_line
          
          # คำนวณระยะ Delta
          disp = pt_on_line - @drag_data[:start_point]
          delta = disp.dot(@drag_data[:axis_vec])
          
          # ถ้าลากด้านที่เป็นลบ (ซ้าย/หน้า/ล่าง) ทิศทางจะตรงข้าม
          if [:left, :front, :bottom].include?(@hover_face_info[:side])
            delta = -delta
          end
          
          new_val = @drag_data[:start_val] + delta
          new_val = 10.mm if new_val < 10.mm # กันไม่ให้เล็กเกินไป
          
          @drag_data[:current_val] = new_val
          Sketchup.vcb_value = new_val
        end
        
        def update_drag_by_value(length)
          @drag_data[:current_val] = length
        end
        
        def draw_preview_box(view)
          # วาดกล่องสีแดงแสดงขนาดใหม่
          w, h, d = @w, @h, @d
          
          # อัปเดตขนาดด้านที่กำลังลาก
          case @hover_face_info[:axis]
          when :width then w = @drag_data[:current_val]
          when :height then h = @drag_data[:current_val]
          when :depth then d = @drag_data[:current_val]
          end
          
          # คำนวณจุดมุมกล่อง (Local)
          pts = [
            [0,0,0], [w,0,0], [w,d,0], [0,d,0],
            [0,0,h], [w,0,h], [w,d,h], [0,d,h]
          ]
          
          # แปลงเป็น World Coordinate
          t = @group.transformation
          
          # ถ้าลากด้านลบ (ซ้าย/หน้า/ล่าง) ต้องขยับจุด Origin ของการวาดพรีวิวถอยหลัง
          shift_vec = Geom::Vector3d.new(0,0,0)
          if [:left, :front, :bottom].include?(@hover_face_info[:side])
             diff = @drag_data[:current_val] - @drag_data[:start_val]
             axis = @drag_data[:axis_vec]
             # ขยับ Origin ไปในทิศตรงข้ามกับแกน เท่ากับส่วนต่างที่เพิ่มขึ้น
             shift_vec = axis.normalize
             shift_vec.length = diff.abs
             shift_vec.reverse! if diff > 0 # ถ้าขยาย ให้ถอยหลัง
             # ถ้าหด (diff < 0) ให้เดินหน้า (ไม่ต้อง reverse เพราะ axis เป็นบวกอยู่แล้ว)
          end
          
          pts.map! { |p| 
             pt = Geom::Point3d.new(p)
             pt.transform!(t) 
             pt.offset!(shift_vec)
             pt
          }
          
          # วาดเส้น
          view.drawing_color = "red"
          view.line_width = 2
          lines = [
            [0,1], [1,2], [2,3], [3,0], # ล่าง
            [4,5], [5,6], [6,7], [7,4], # บน
            [0,4], [1,5], [2,6], [3,7]  # เสา
          ]
          lines.each { |i, j| view.draw(GL_LINES, pts[i], pts[j]) }
        end
        
        def commit_resize
          return unless @drag_data
          
          new_w, new_h, new_d = @w, @h, @d
          diff = @drag_data[:current_val] - @drag_data[:start_val]
          
          case @hover_face_info[:axis]
          when :width then new_w = @drag_data[:current_val]
          when :height then new_h = @drag_data[:current_val]
          when :depth then new_d = @drag_data[:current_val]
          end
          
          # คำนวณการย้ายตำแหน่ง Group (กรณีขยายด้านซ้าย/หน้า/ล่าง)
          shift_vec = nil
          if [:left, :front, :bottom].include?(@hover_face_info[:side]) && diff.abs > 0.001.mm
             axis = @drag_data[:axis_vec]
             shift_vec = axis.normalize
             shift_vec.length = diff.abs
             # ถ้าขยาย (diff > 0) ต้องย้าย Group ถอยหลัง (Reverse Axis)
             # ถ้าหด (diff < 0) ต้องย้าย Group เดินหน้า (Forward Axis)
             shift_vec.reverse! if diff > 0
          end
          
          @model.start_operation('Resize Cabinet', true)
          
          # 1. สร้าง Geometry ใหม่ใน Group เดิม
          cabinet = GHP_Woodsmart::Design::Cabinet.new(new_w, new_h, new_d)
          cabinet.update_geometry(@group)
          
          # 2. ย้าย Group หากจำเป็น
          if shift_vec
             t_move = Geom::Transformation.translation(shift_vec)
             @group.transform!(t_move)
          end
          
          @model.commit_operation
          
          # รีเซ็ตสถานะ
          @state = :select
          @drag_data = nil
          load_current_dims # โหลดค่าใหม่เพื่อเตรียมทำต่อ
          Sketchup.status_text = "Select a face to resize along its axis."
        end
      end
    end
  end
end