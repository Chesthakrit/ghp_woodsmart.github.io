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
          
          @selection = @model.selection
          @state = :select
          @group = nil
          @hover_handle = nil
          @drag_data = nil
          
          # ตรวจสอบว่ามีการเลือก Ref Box อยู่หรือไม่
          if @selection.length == 1 && @selection.first.is_a?(Sketchup::Group) && @selection.first.name.start_with?("Ref Box")
            @group = @selection.first
            load_current_dims
            calculate_handles
            Sketchup.status_text = "Click and drag a handle to resize."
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
        
        def calculate_handles
           t = @group.transformation
           
           # คำนวณจุดกึ่งกลางของแต่ละด้าน (Local -> World)
           # Right (Width +)
           pt_r = Geom::Point3d.new(@w, @d/2.0, @h/2.0).transform(t)
           # Left (Width -)
           pt_l = Geom::Point3d.new(0, @d/2.0, @h/2.0).transform(t)
           # Back (Depth +)
           pt_b = Geom::Point3d.new(@w/2.0, @d, @h/2.0).transform(t)
           # Front (Depth -)
           pt_f = Geom::Point3d.new(@w/2.0, 0, @h/2.0).transform(t)
           # Top (Height +)
           pt_t = Geom::Point3d.new(@w/2.0, @d/2.0, @h).transform(t)
           # Bottom (Height -)
           pt_bt = Geom::Point3d.new(@w/2.0, @d/2.0, 0).transform(t)
           
           @handles = [
             { :pt => pt_r, :vec => t.xaxis, :axis_type => :width, :side => :right, :color => "red" },
             { :pt => pt_l, :vec => t.xaxis.reverse, :axis_type => :width, :side => :left, :color => "red" },
             { :pt => pt_b, :vec => t.yaxis, :axis_type => :depth, :side => :back, :color => "green" },
             { :pt => pt_f, :vec => t.yaxis.reverse, :axis_type => :depth, :side => :front, :color => "green" },
             { :pt => pt_t, :vec => t.zaxis, :axis_type => :height, :side => :top, :color => "blue" },
             { :pt => pt_bt, :vec => t.zaxis.reverse, :axis_type => :height, :side => :bottom, :color => "blue" }
           ]
        end

        def onSetCursor
          # 632 = Move Cursor, 0 = Arrow
          cursor = @state == :drag ? 632 : 0 
          ::UI.set_cursor(cursor)
        end

        def deactivate(view)
          view.invalidate
        end
        
        def onMouseMove(flags, x, y, view)
          @ip.pick(view, x, y)
          
          if @state == :select
            pick_handle(x, y, view)
          elsif @state == :drag
            process_drag(x, y, view)
          end
          view.invalidate
        end
        
        def pick_handle(x, y, view)
          @hover_handle = nil
          # ตรวจสอบระยะห่างเมาส์กับจุด Handle (Screen Space)
          @handles.each do |h|
            screen_pt = view.screen_coords(h[:pt])
            if screen_pt.distance([x, y, 0]) < 15 # ระยะ 15 pixels
              @hover_handle = h
              break
            end
          end
          
          if @hover_handle
             Sketchup.status_text = "Resize #{@hover_handle[:axis_type].to_s.capitalize} (#{@hover_handle[:side]})"
          else
             Sketchup.status_text = "Click and drag a handle to resize."
          end
        end
        
        def onLButtonDown(flags, x, y, view)
          if @state == :select && @hover_handle
            start_drag(x, y, view)
          elsif @state == :drag
            commit_resize
          end
        end

        def onCancel(reason, view)
          if @state == :drag
            @state = :select
            @drag_data = nil
            Sketchup.status_text = "Click and drag a handle to resize."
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
            txt = text.strip
            # ตรวจสอบว่ามีเครื่องหมาย = นำหน้าหรือไม่
            if txt.start_with?('=')
              # กรณีระบุค่าจริง (Absolute) เช่น =900
              val = txt[1..-1].to_l
            else
              # กรณีระบุระยะทาง (Distance) ให้บวก/ลบ ตามทิศทางการลาก
              dist = txt.to_l.abs
              current_delta = @drag_data[:current_val] - @drag_data[:start_val]
              
              if current_delta < -0.001.mm # กำลังหด (Shrinking)
                val = @drag_data[:start_val] - dist
              else # กำลังขยาย (Expanding) หรืออยู่กับที่
                val = @drag_data[:start_val] + dist
              end
            end
            
            val = 10.mm if val < 10.mm # ป้องกันไม่ให้ค่าน้อยเกินไป
            update_drag_by_value(val)
            commit_resize
          rescue ArgumentError
            ::UI.beep # แจ้งเตือนถ้าใส่ค่าผิด
          end
        end
        
        def draw(view)
          if @state == :select
             draw_handles(view)
             
          elsif @state == :drag && @drag_data
             # วาดกล่องพรีวิวขนาดใหม่
             draw_preview_box(view)
             
             # วาด Handle ที่กำลังลาก
             draw_handle(@hover_handle, view, true)
             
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
        
        def draw_handles(view)
          # วาดเส้นเชื่อมระหว่างจุด (แกน)
          view.line_width = 1
          view.line_stipple = ""
          
          # คู่แกน: 0-1 (Width), 2-3 (Depth), 4-5 (Height)
          pairs = [[0,1], [2,3], [4,5]]
          pairs.each do |i, j|
            pt1 = @handles[i][:pt]
            pt2 = @handles[j][:pt]
            color = @handles[i][:color]
            
            view.drawing_color = color
            view.draw(GL_LINES, pt1, pt2)
          end

          @handles.each do |h|
            is_hover = (@hover_handle == h)
            draw_handle(h, view, is_hover)
          end
        end
        
        def draw_handle(h, view, is_hover)
          pt = h[:pt]
          color = is_hover ? "yellow" : h[:color]
          
          view.drawing_color = color
          view.line_width = 3
          
          # วาดจุดสี่เหลี่ยมทึบ
          view.draw_points(pt, 8, 2, color)
        end
        
        private
        
        def start_drag(x, y, view)
          @state = :drag
          
          # ใช้ Vector ของ Handle เป็นแกนการลาก
          axis_vec = @hover_handle[:vec]
          
          start_val = case @hover_handle[:axis_type]
                      when :width then @w
                      when :height then @h
                      when :depth then @d
                      end
          
          @drag_data = {
            :axis_vec => axis_vec,
            :start_val => start_val,
            :current_val => start_val,
            :start_point => @hover_handle[:pt]
          }
          
          @snap_point = nil
          @snap_proj_point = nil
          
          Sketchup.vcb_label = @hover_handle[:axis_type].to_s.capitalize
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
          # Project ลงบนแกน Handle (ซึ่งชี้ออกด้านนอกเสมอ)
          delta = disp.dot(@drag_data[:axis_vec])
          
          # ไม่ต้องกลับเครื่องหมาย เพราะ Handle Vector ชี้ออกด้านนอก
          # ถ้าลากออก (ขยาย) dot product เป็นบวก -> ค่าเพิ่มขึ้น
          # ถ้าลากเข้า (หด) dot product เป็นลบ -> ค่าลดลง
          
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
          case @hover_handle[:axis_type]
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
          if [:left, :front, :bottom].include?(@hover_handle[:side])
             diff = @drag_data[:current_val] - @drag_data[:start_val]
             # Shift Origin ไปตามทิศทางของ Handle Vector ด้วยระยะ diff
             shift_vec = @hover_handle[:vec].clone
             shift_vec.length = diff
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
          
          case @hover_handle[:axis_type]
          when :width then new_w = @drag_data[:current_val]
          when :height then new_h = @drag_data[:current_val]
          when :depth then new_d = @drag_data[:current_val]
          end
          
          # คำนวณการย้ายตำแหน่ง Group (กรณีขยายด้านซ้าย/หน้า/ล่าง)
          shift_vec = nil
          if [:left, :front, :bottom].include?(@hover_handle[:side]) && diff.abs > 0.001.mm
             shift_vec = @hover_handle[:vec].clone
             shift_vec.length = diff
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
          calculate_handles # คำนวณตำแหน่ง Handle ใหม่
          Sketchup.status_text = "Click and drag a handle to resize."
        end
      end
    end
  end
end