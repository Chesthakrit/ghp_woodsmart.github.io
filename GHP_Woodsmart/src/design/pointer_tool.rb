module GHP_Woodsmart
  module Design
    class PointerTool
      def activate
        # ใช้ Cursor มาตรฐาน (0 = Select Tool/Arrow ซึ่งเป็นเมาส์สีขาวปกติ)
        @cursor_id = 0 
        Sketchup.status_text = "Hover to preview. Click to select a starting plane."
        
        # เปิด Layer ระนาบเพื่อให้เครื่องมือนี้มองเห็นและคลิกได้
        layer = Sketchup.active_model.layers["GHP_RefBox_Planes"]
        layer.visible = true if layer
        
        @preview_face = nil   # ระนาบที่เมาส์ชี้อยู่ (Preview)
        @selected_face = nil  # ระนาบที่ถูกเลือก (Selected)
        @preview_side = nil
        @selected_side = nil
        @current_group = nil
        @face_cache = {}      # เก็บระนาบทั้ง 6 ด้านของตู้ปัจจุบัน {:left => face, ...}
        @hovered_transform = nil
      end

      def deactivate(view)
        # ปิด Layer ระนาบกลับไปซ่อนเหมือนเดิม เมื่อออกจากเครื่องมือนี้
        layer = Sketchup.active_model.layers["GHP_RefBox_Planes"]
        layer.visible = false if layer
        view.invalidate
      end

      def onMouseMove(flags, x, y, view)
        @last_x, @last_y = x, y
        
        ph = view.pick_helper
        ph.do_pick(x, y)
        
        # หา Face ที่เมาส์ชี้อยู่
        face = ph.picked_face
        unless face
          reset_preview(view)
          return
        end
        
        # ตรวจสอบว่าเป็น RefBox หรือไม่
        mat = face.material
        unless mat && mat.name.start_with?("GHP_RefBox_")
          reset_preview(view)
          return
        end
        
        # หา Group แม่ของ Face นี้
        path = ph.path_at(0)
        group = path.find { |e| e.is_a?(Sketchup::Group) && e.name.start_with?("Ref Box") }
        unless group
          reset_preview(view)
          return
        end
        
        # ถ้าเปลี่ยน Group ให้ Cache ข้อมูลระนาบใหม่
        if group != @current_group
          @current_group = group
          cache_faces(group)
        end
        
        # ระบุว่าเมาส์ชี้ที่ด้านไหน
        side = identify_side(face, group)
        
        if side && side != @preview_side
          @preview_side = side
          @preview_face = @face_cache[side]
          @hovered_transform = ph.transformation_at(0)
          
          update_status_text
          view.invalidate
        end
      end
      
      def reset_preview(view)
        if @preview_side
          @preview_side = nil
          @preview_face = nil
          update_status_text
          view.invalidate
        end
      end
      
      def onLButtonDown(flags, x, y, view)
        if @preview_side
          @selected_side = @preview_side
          @selected_face = @preview_face
          update_status_text
          view.invalidate
        end
      end

      def update_status_text
        if @selected_side
          Sketchup.status_text = "Selected: #{@selected_side.to_s.capitalize}. Use Arrow Keys to cycle. Press ENTER to inspect."
        elsif @preview_side
          Sketchup.status_text = "Preview: #{@preview_side.to_s.capitalize}. Click to select."
        else
          Sketchup.status_text = "Hover over a RefBox plane."
        end
      end

      def draw(view)
        # วาด Preview (จางๆ)
        if @preview_face && @preview_face.valid? && @preview_face != @selected_face
          draw_highlight(view, @preview_face, 0.2, 1)
        end
        
        # วาด Selected (เข้มๆ)
        if @selected_face && @selected_face.valid?
          draw_highlight(view, @selected_face, 0.6, 3)
        end
      end
      
      def draw_highlight(view, face, alpha, line_width)
        mat = face.material
        return unless mat && mat.name.start_with?("GHP_RefBox_")
        
        color = mat.color
        color.alpha = alpha
        
        view.drawing_color = color
        
        t = @hovered_transform || Geom::Transformation.new
        points = face.outer_loop.vertices.map { |v| v.position.transform(t) }
        
        view.draw(GL_POLYGON, points)
        view.line_width = line_width
        view.drawing_color = "white"
        view.draw(GL_LINE_LOOP, points)
      end

      def onSetCursor
        ::UI.set_cursor(@cursor_id)
      end

      # จัดการปุ่มลูกศรและ Enter
      def onKeyDown(key, repeat, flags, view)
        return unless @selected_side && !@face_cache.empty?

        # ตารางการเปลี่ยนด้าน (Transitions)
        # [Left, Right, Up, Down]
        transitions = {
          :front  => { :left => :left,  :right => :right, :up => :top,    :down => :bottom },
          :back   => { :left => :right, :right => :left,  :up => :bottom, :down => :top },
          :left   => { :left => :back,  :right => :front, :up => :top,    :down => :bottom },
          :right  => { :left => :front, :right => :back,  :up => :top,    :down => :bottom },
          :top    => { :left => :left,  :right => :right, :up => :back,   :down => :front },
          :bottom => { :left => :left,  :right => :right, :up => :front,  :down => :back }
        }

        next_side = nil
        case key
        when 37  then next_side = transitions[@selected_side][:left] # VK_LEFT
        when 39 then next_side = transitions[@selected_side][:right] # VK_RIGHT
        when 38    then next_side = transitions[@selected_side][:up] # VK_UP
        when 40  then next_side = transitions[@selected_side][:down] # VK_DOWN
        when 13 # VK_RETURN (Enter)
          show_info
          return
        end

        if next_side && @face_cache[next_side]
          @selected_side = next_side
          @selected_face = @face_cache[next_side]
          update_status_text
          view.invalidate
        end
      end

      # Cache ระนาบทั้ง 6 ของ Group
      def cache_faces(group)
        @face_cache = {}
        
        # ดึงขนาดจาก Attribute เพื่อคำนวณตำแหน่ง
        data = GHP_Woodsmart::Utils::Attributes.get_part_data(group)
        w = data[:width].to_f
        h = data[:height].to_f
        d = data[:depth].to_f
        
        # วนลูปหา Face และระบุตำแหน่ง
        group.entities.grep(Sketchup::Face).each do |face|
          mat = face.material
          next unless mat && mat.name.start_with?("GHP_RefBox_")
          
          # ใช้จุดกึ่งกลางของ Face เทียบกับขนาดตู้เพื่อระบุด้าน
          # (ใช้ Local Coordinate ของ Group)
          center = face.bounds.center
          
          side = nil
          if (center.x - 0).abs < 1.mm then side = :left
          elsif (center.x - w).abs < 1.mm then side = :right
          elsif (center.y - 0).abs < 1.mm then side = :front
          elsif (center.y - d).abs < 1.mm then side = :back
          elsif (center.z - 0).abs < 1.mm then side = :bottom
          elsif (center.z - h).abs < 1.mm then side = :top
          end
          
          @face_cache[side] = face if side
        end
      end

      def identify_side(face, group)
        # ใช้ Logic เดียวกับ cache_faces แต่สำหรับ face เดียว
        data = GHP_Woodsmart::Utils::Attributes.get_part_data(group)
        w = data[:width].to_f
        h = data[:height].to_f
        d = data[:depth].to_f
        
        center = face.bounds.center
        if (center.x - 0).abs < 1.mm then :left
        elsif (center.x - w).abs < 1.mm then :right
        elsif (center.y - 0).abs < 1.mm then :front
        elsif (center.y - d).abs < 1.mm then :back
        elsif (center.z - 0).abs < 1.mm then :bottom
        elsif (center.z - h).abs < 1.mm then :top
        else nil
        end
      end

      def show_info
        return unless @selected_face && @current_group

        # 1. ดึงขนาดรวมของตู้มาเตรียมไว้
        data = GHP_Woodsmart::Utils::Attributes.get_part_data(@current_group)
        box_w = data[:width].to_f
        box_h = data[:height].to_f
        box_d = data[:depth].to_f

        best_face = @selected_face
        # ใช้ Local Coordinate (อิงจาก Group ของตู้)
        center = best_face.bounds.center
        normal = best_face.normal

        msg = ""
        # ตัวแปรสำหรับเก็บขนาดของระนาบนั้นๆ
        plane_width = 0.0
        plane_height = 0.0
        
        # เช็คแกน X (Left/Right) - สีแดง
        if normal.parallel?([1, 0, 0])
          # ระนาบข้าง: กว้าง = ลึกตู้, สูง = สูงตู้
          plane_width = box_d
          plane_height = box_h
          val = center.x.to_mm
          if center.x.abs < 0.1.mm # ถ้าค่า X ใกล้ 0 คือด้านซ้าย
            msg = "Left Plane (ps_l) = #{val.round(2)}"
          else
            msg = "Right Plane (ps_r) = #{val.round(2)}"
          end
        
        # เช็คแกน Y (Front/Back) - สีเขียว
        elsif normal.parallel?([0, 1, 0])
          # ระนาบหน้า/หลัง: กว้าง = กว้างตู้, สูง = สูงตู้
          plane_width = box_w
          plane_height = box_h
          val = center.y.to_mm
          if center.y.abs < 0.1.mm # ถ้าค่า Y ใกล้ 0 คือด้านหน้า (ตามสูตร ps_f=0)
            msg = "Front Plane (ps_f) = #{val.round(2)}"
          else
            msg = "Back Plane (ps_b) = #{val.round(2)}"
          end
          
        # เช็คแกน Z (Top/Bottom) - สีน้ำเงิน
        elsif normal.parallel?([0, 0, 1])
          # ระนาบบน/ล่าง: กว้าง = กว้างตู้, สูง = ลึกตู้
          plane_width = box_w
          plane_height = box_d
          val = center.z.to_mm
          if center.z.abs < 0.1.mm # ถ้าค่า Z ใกล้ 0 คือด้านล่าง
            msg = "Bottom Plane (ps_bt) = #{val.round(2)}"
          else
            msg = "Top Plane (ps_t) = #{val.round(2)}"
          end
        end

        # แสดงผล
        if msg != ""
          msg += "\nPlane Size: #{plane_width.to_mm.round}mm x #{plane_height.to_mm.round}mm"
          ::UI.messagebox(msg)
        end
      end
    end
  end
end