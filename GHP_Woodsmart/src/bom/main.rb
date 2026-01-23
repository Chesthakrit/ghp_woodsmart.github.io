require_relative 'settings'

module GHP_Woodsmart
  module BOM
    def self.export
      model = Sketchup.active_model
      selection = model.selection
      
      # If selection is empty, use the whole model
      entities = selection.empty? ? model.active_entities : selection
      
      parts = []
      self.collect_parts(entities, parts)
      
      if parts.empty?
        ::UI.messagebox("No parts found with GHP attributes!")
        return
      end
      
      # Generate CSV Content
      csv_string = "No.,Part Name,Type,Material,Thickness,Width,Length,Edge Top,Edge Bottom,Edge Left,Edge Right\n"
      
      parts.each_with_index do |part_info, index|
        attr = part_info[:attributes]
        bbox_dims = part_info[:dims] # [width, length, thickness]
        
        # Parse edge banding (assume stored as JSON string)
        edge = {}
        begin
            edge = JSON.parse(attr[:edge_banding] || '{}')
        rescue
            edge = {}
        end

        row = [
            index + 1,
            attr[:part_name] || "Unnamed",
            attr[:part_type] || "Unknown",
            attr[:material_code] || "Default",
            attr[:thickness] || bbox_dims[2].to_f.to_mm, # Use attribute thicknes OR measured thickness
            bbox_dims[0].to_f.to_mm, # Width
            bbox_dims[1].to_f.to_mm, # Length
            edge['top'] || '-',
            edge['bottom'] || '-',
            edge['front'] || '-', # Remapped front/back/left/right as needed later
            edge['back'] || '-'
        ]
        
        csv_string << row.join(',') << "\n"
      end
      
      # Save File Dialog
      path = ::UI.savepanel("Save BOM CSV", "c:\\", "BOM_Report.csv")
      return unless path
      
      begin
        File.write(path, csv_string)
        ::UI.messagebox("BOM Exported Successfully to:\n#{path}")
        # Optional: Open the file automatically
        ::UI.openURL("file:///#{path}")
      rescue => e
        ::UI.messagebox("Error saving file: #{e.message}")
      end
    end

    # Recursive method to find parts
    def self.collect_parts(entities, parts_list)
        entities.each do |entity|
            # Check if it's a group or component
            next unless entity.is_a?(Sketchup::Group) || entity.is_a?(Sketchup::ComponentInstance)
            
            # Check for GHP attributes
            data = GHP_Woodsmart::Utils::Attributes.get_part_data(entity)
            
            if !data.empty?
                # It's a GHP part!
                # Calculate dimensions relative to the definition (local size)
                bbox = entity.bounds
                # Note: This is a simple correct bounding box check. 
                # For rotated parts within nested components, we might need transformation checks.
                # For now, we assume local bounds.
                
                dims = [bbox.width, bbox.height, bbox.depth].sort # Sort to get smallest as thickness
                # Width = Middle, Length = Max, Thickness = Min
                # Usually: Thickness, Width, Long
                
                parts_list << {
                    :entity => entity,
                    :attributes => data,
                    :dims => [dims[1], dims[2], dims[0]] # W, L, T (Sorted: 0=min, 2=max)
                }
            end
            
            # Recursively check children
            if entity.is_a?(Sketchup::Group)
                self.collect_parts(entity.entities, parts_list)
            elsif entity.is_a?(Sketchup::ComponentInstance)
                self.collect_parts(entity.definition.entities, parts_list)
            end
        end
    end
  end
end
