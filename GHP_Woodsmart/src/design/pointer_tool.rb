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
        view.invalidate
      end

      def onMouseMove(flags, x, y, view)
        @last_x, @last_y = x, y
        
        ph = view.pick_helper
        ph.do_pick(x, y)
        
        new_group = nil
        new_side = nil
        
        # 1. ลองหาจากการชี้วัตถุจริงก่อน (เช่น V-Panel ที่มีเนื้อไม้)
        face = ph.picked_face
        if face
          path = ph.path_at(0)
          group = path.find { |e| e.is_a?(Sketchup::Group) && (e.name.start_with?("Ref Box") || e.name.start_with?("V-Panel")) }
          
          if group
             # ระบุด้านจาก Face ที่ชี้โดน
             side = identify_side(face, group)
             if side
               new_group = group
               new_side = side
             end
          end
        end
        
        # 2. ถ้าไม่เจอวัตถุจริง ให้ลองคำนวณ Raycast กับ RefBox (Virtual Box)
        unless new_group
           hit = pick_virtual_refbox(view, x, y)
           if hit
             new_group = hit[:group]
             new_side = hit[:side]
           end
        end
        
        # อัปเดตสถานะ
        if new_group != @current_group || new_side != @preview_side
          @current_group = new_group
          @preview_side = new_side
          
          # คำนวณจุดที่จะวาดพรีวิวเตรียมไว้เลย
          if @current_group && @preview_side
            @preview_points = calculate_plane_points(@current_group, @preview_side)
          else
            @preview_points = nil
          end
          
          update_status_text
          view.invalidate
        elsif new_group.nil? && @current_group
          reset_preview(view)
        end
      end
      
      def reset_preview(view)
        if @preview_side
          @preview_side = nil
          @current_group = nil
          @preview_points = nil
          update_status_text
          view.invalidate
        end
      end
      
      def onLButtonDown(flags, x, y, view)
        if @preview_side && @current_group
          @selected_side = @preview_side
          @selected_group = @current_group
          @selected_points = @preview_points # จำจุดที่เลือกไว้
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
        if @preview_points && (@preview_side != @selected_side || @current_group != @selected_group)
          draw_highlight(view, @preview_points, @preview_side, 0.2, 1)
        end
        
        # วาด Selected (เข้มๆ)
        if @selected_points
          draw_highlight(view, @selected_points, @selected_side, 0.6, 3)
        end
      end
      
      def draw_highlight(view, points, side, alpha, line_width)
        # กำหนดสีตามด้าน (แดง/เขียว/น้ำเงิน)
        color = case side
                when :left, :right then Sketchup::Color.new("red")
                when :front, :back then Sketchup::Color.new("green")
                when :top, :bottom then Sketchup::Color.new("blue")
                else Sketchup::Color.new("orange")
                end
        
        color.alpha = alpha
        
        view.drawing_color = color
        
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
        return unless @selected_side && @selected_group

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

        if next_side
          @selected_side = next_side
          # คำนวณจุดใหม่สำหรับด้านใหม่
          @selected_points = calculate_plane_points(@selected_group, @selected_side)
          update_status_text
          view.invalidate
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
      
      # ฟังก์ชันคำนวณ Raycast หาด้านของ RefBox (Virtual Box)
      def pick_virtual_refbox(view, x, y)
        ray = view.pickray(x, y)
        eye = ray[0]
        dir = ray[1]
        
        best_dist = Float::INFINITY
        best_hit = nil
        
        # วนลูปหา RefBox ทั้งหมดในโมเดล
        Sketchup.active_model.active_entities.grep(Sketchup::Group).each do |g|
          next unless g.name.start_with?("Ref Box")
          
          data = GHP_Woodsmart::Utils::Attributes.get_part_data(g)
          next if data.empty?
          w, h, d = data[:width].to_f, data[:height].to_f, data[:depth].to_f
          
          # แปลง Ray เข้าสู่ Local Space ของ Group
          tr = g.transformation
          inv_tr = tr.inverse
          local_eye = eye.transform(inv_tr)
          local_dir = dir.transform(inv_tr).normalize
          
          # ตรวจสอบการชนกับ 6 ระนาบ
          planes = [
            { :side => :left,   :norm => [-1,0,0], :pt => [0,0,0], :u => [0,1,0], :v => [0,0,1], :ud => d, :vd => h },
            { :side => :right,  :norm => [1,0,0],  :pt => [w,0,0], :u => [0,1,0], :v => [0,0,1], :ud => d, :vd => h },
            { :side => :front,  :norm => [0,-1,0], :pt => [0,0,0], :u => [1,0,0], :v => [0,0,1], :ud => w, :vd => h },
            { :side => :back,   :norm => [0,1,0],  :pt => [0,d,0], :u => [1,0,0], :v => [0,0,1], :ud => w, :vd => h },
            { :side => :bottom, :norm => [0,0,-1], :pt => [0,0,0], :u => [1,0,0], :v => [0,1,0], :ud => w, :vd => d },
            { :side => :top,    :norm => [0,0,1],  :pt => [0,0,h], :u => [1,0,0], :v => [0,1,0], :ud => w, :vd => d }
          ]
          
          planes.each do |p|
            # ใช้ฟังก์ชันของ SketchUp API เพื่อหาจุดตัด Ray-Plane
            skp_plane = [Geom::Point3d.new(p[:pt]), Geom::Vector3d.new(p[:norm])]
            skp_line = [local_eye, local_dir]
            hit_pt = Geom.intersect_line_plane(skp_line, skp_plane)
            
            # ถ้าขนานกัน หรือไม่ตัด จะได้ค่า nil
            next unless hit_pt
            
            # ตรวจสอบว่าจุดตัดอยู่ด้านหน้าของกล้องหรือไม่
            vec_to_hit = hit_pt - local_eye
            next if vec_to_hit.dot(local_dir) < 0
            
            # ตรวจสอบขอบเขต (Bounds)
            diff = hit_pt - Geom::Point3d.new(p[:pt])
            u_val = diff % Geom::Vector3d.new(p[:u])
            v_val = diff % Geom::Vector3d.new(p[:v])
            
            if u_val >= -0.001 && u_val <= p[:ud] + 0.001 && v_val >= -0.001 && v_val <= p[:vd] + 0.001
               # เจอจุดตัดที่ถูกต้อง
               world_hit = hit_pt.transform(tr)
               dist = eye.distance(world_hit)
               
               if dist < best_dist
                 best_dist = dist
                 best_hit = { :group => g, :side => p[:side] }
               end
            end
          end
        end
        
        best_hit
      end
      
      # สร้างจุด 4 มุมของระนาบเพื่อใช้วาด
      def calculate_plane_points(group, side)
        data = GHP_Woodsmart::Utils::Attributes.get_part_data(group)
        w, h, d = data[:width].to_f, data[:height].to_f, data[:depth].to_f
        
        pts = []
        case side
        when :left   then pts = [[0,0,0], [0,d,0], [0,d,h], [0,0,h]]
        when :right  then pts = [[w,0,0], [w,d,0], [w,d,h], [w,0,h]]
        when :front  then pts = [[0,0,0], [w,0,0], [w,0,h], [0,0,h]]
        when :back   then pts = [[0,d,0], [w,d,0], [w,d,h], [0,d,h]]
        when :bottom then pts = [[0,0,0], [w,0,0], [w,d,0], [0,d,0]]
        when :top    then pts = [[0,0,h], [w,0,h], [w,d,h], [0,d,h]]
        end
        
        tr = group.transformation
        pts.map { |p| Geom::Point3d.new(p).transform(tr) }
      end

      def show_info
        return unless @selected_side && @selected_group

        # 1. ดึงขนาดรวมของตู้มาเตรียมไว้
        data = GHP_Woodsmart::Utils::Attributes.get_part_data(@selected_group)
        box_w = data[:width].to_f
        box_h = data[:height].to_f
        box_d = data[:depth].to_f

        is_v_panel = @selected_group.name.start_with?("V-Panel")
        prefix = is_v_panel ? "ps_panel_" : "ps_"

        msg = ""
        # ตัวแปรสำหรับเก็บขนาดของระนาบนั้นๆ
        plane_width = 0.0
        plane_height = 0.0
        
        case @selected_side
        when :left, :right
          # ระนาบข้าง: กว้าง = ลึกตู้, สูง = สูงตู้
          plane_width = box_d
          plane_height = box_h
          
          if @selected_side == :left
            val = 0.0
            msg = "Left Plane (#{prefix}l) = #{val.round(2)}"
          else
            val = box_w.to_mm
            msg = "Right Plane (#{prefix}r) = #{val.round(2)}"
          end
        
        when :front, :back
          # ระนาบหน้า/หลัง: กว้าง = กว้างตู้, สูง = สูงตู้
          plane_width = box_w
          plane_height = box_h
          
          if @selected_side == :front
            val = 0.0
            msg = "Front Plane (#{prefix}f) = #{val.round(2)}"
          else
            val = box_d.to_mm
            msg = "Back Plane (#{prefix}b) = #{val.round(2)}"
          end
          
        when :top, :bottom
          # ระนาบบน/ล่าง: กว้าง = กว้างตู้, สูง = ลึกตู้
          plane_width = box_w
          plane_height = box_d
          
          if @selected_side == :bottom
            val = 0.0
            msg = "Bottom Plane (#{prefix}bt) = #{val.round(2)}"
          else
            val = box_h.to_mm
            msg = "Top Plane (#{prefix}t) = #{val.round(2)}"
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