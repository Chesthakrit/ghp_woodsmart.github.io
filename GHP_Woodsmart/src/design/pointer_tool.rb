module GHP_Woodsmart
  module Design
    class PointerTool
      def activate
        # ใช้ Cursor มาตรฐาน (0 = Select Tool/Arrow ซึ่งเป็นเมาส์สีขาวปกติ)
        @cursor_id = 0 
        Sketchup.status_text = "Click on a plane to inspect its value (ps_...)"
        
        # เปิด Layer ระนาบเพื่อให้เครื่องมือนี้มองเห็นและคลิกได้
        layer = Sketchup.active_model.layers["GHP_RefBox_Planes"]
        layer.visible = true if layer
        
        @hovered_face = nil
      end

      def deactivate(view)
        # ปิด Layer ระนาบกลับไปซ่อนเหมือนเดิม เมื่อออกจากเครื่องมือนี้
        layer = Sketchup.active_model.layers["GHP_RefBox_Planes"]
        layer.visible = false if layer
        view.invalidate
      end

      def onMouseMove(flags, x, y, view)
        ph = view.pick_helper
        ph.do_pick(x, y)
        face = ph.picked_face
        
        # ตรวจสอบการเปลี่ยนเป้าหมายเพื่อสั่งวาดใหม่ (Highlight)
        if face != @hovered_face
          @hovered_face = face
          @hovered_transform = ph.transformation_at(0) # เก็บค่า Transformation ของ Group
          view.invalidate
        end
      end

      def draw(view)
        # วาด Highlight สีทับระนาบที่เมาส์ชี้อยู่
        return unless @hovered_face && @hovered_face.valid?
        
        mat = @hovered_face.material
        return unless mat && mat.name.start_with?("GHP_RefBox_")
        
        # ดึงสีจาก Material เดิมมาแสดงผลแบบกึ่งโปร่งแสง
        color = mat.color
        color.alpha = 0.4 
        
        view.drawing_color = color
        
        # แปลงพิกัดจุดจาก Local เป็น World Coordinate เพื่อให้แสดงผลตรงตำแหน่งจริง
        t = @hovered_transform || Geom::Transformation.new
        points = @hovered_face.outer_loop.vertices.map { |v| v.position.transform(t) }
        
        # วาดแผ่นสีและเส้นขอบ
        view.draw(GL_POLYGON, points)
        view.line_width = 2
        view.drawing_color = "white"
        view.draw(GL_LINE_LOOP, points)
      end

      def onSetCursor
        ::UI.set_cursor(@cursor_id)
      end

      def onLButtonDown(flags, x, y, view)
        ph = view.pick_helper
        ph.do_pick(x, y)
        best_face = ph.picked_face
        
        return unless best_face

        # คำนวณหาค่าระนาบจากตำแหน่งจุดกึ่งกลางของ Face
        # ใช้ Local Coordinate (อิงจาก Group ของตู้)
        center = best_face.bounds.center
        normal = best_face.normal

        msg = ""
        
        # เช็คแกน X (Left/Right) - สีแดง
        if normal.parallel?([1, 0, 0])
          val = center.x.to_mm
          if center.x.abs < 0.1.mm # ถ้าค่า X ใกล้ 0 คือด้านซ้าย
            msg = "Left Plane (ps_l) = #{val.round(2)}"
          else
            msg = "Right Plane (ps_r) = #{val.round(2)}"
          end
        
        # เช็คแกน Y (Front/Back) - สีเขียว
        elsif normal.parallel?([0, 1, 0])
          val = center.y.to_mm
          if center.y.abs < 0.1.mm # ถ้าค่า Y ใกล้ 0 คือด้านหน้า (ตามสูตร ps_f=0)
            msg = "Front Plane (ps_f) = #{val.round(2)}"
          else
            msg = "Back Plane (ps_b) = #{val.round(2)}"
          end
          
        # เช็คแกน Z (Top/Bottom) - สีน้ำเงิน
        elsif normal.parallel?([0, 0, 1])
          val = center.z.to_mm
          if center.z.abs < 0.1.mm # ถ้าค่า Z ใกล้ 0 คือด้านล่าง
            msg = "Bottom Plane (ps_bt) = #{val.round(2)}"
          else
            msg = "Top Plane (ps_t) = #{val.round(2)}"
          end
        end

        # แสดงผล
        ::UI.messagebox(msg) if msg != ""
      end
    end
  end
end