% Material sweep: same mesh and supports, one full modal solve per material,
% then natural frequencies and a driving-point FRF overlaid for comparison.
% Run from the VirtualImpactLab folder. Edit the settings block first.
clear; clc;
here = fileparts(mfilename('fullpath'));          % run() changes into examples/
app = fileparts(here); addpath(app);              % so +vil resolves from anywhere

%% Settings
file   = fullfile(app,'..','imports','antenna_carrier','Antenna_Mounting_Bracket.step');
clampAxis = 3;          % support plane normal: 1=X, 2=Y, 3=Z
clampAt   = "min";      % "min" or "max" end of the part along clampAxis
tolMm     = 0.05;       % plane tolerance (mm)
nModes    = 8;
hmax      = [];         % [] = vil.suggestMeshSize; set e.g. 2e-3 (m) to refine
dirHit    = [0 0 1];    % hammer/sensor direction (driving point at far end)
mats = {                % name, E (Pa), nu, rho (kg/m^3), zeta
    'AM PA12 (SLS nylon)',          1.7e9,  0.39, 1010, 0.03
    'Aluminium 6061-T6',            68.9e9, 0.33, 2700, 0.01
    'AM AlSi10Mg (LPBF)',           70e9,   0.33, 2670, 0.01
    'Titanium Ti-6Al-4V',           113.8e9,0.342,4430, 0.01
    'Structural steel',             210e9,  0.30, 7850, 0.01
    'CFRP T300/epoxy (quasi-iso)',  50e9,   0.30, 1550, 0.02
    'CFRP IM7/epoxy (quasi-iso)',   60e9,   0.30, 1580, 0.02
    'GFRP E-glass/epoxy (quasi-iso)',20e9,  0.28, 1900, 0.02
    };

%% Import, mesh, supports (done once)
g = vil.importCAD(file);
if isempty(hmax), hmax = vil.suggestMeshSize(g); end
[g,mi] = vil.meshPart(g,hmax);
nodes = g.Mesh.Nodes; surf = vil.extractSurface(g);
x = nodes(clampAxis,:)*1e3;
pos = min(x); if clampAt=="max", pos = max(x); end
fixed = vil.selectNodes(nodes,g.Mesh.Elements,surf, ...
    struct('method',"plane",'axis',clampAxis,'positionMm',pos,'toleranceMm',tolMm));
fprintf('%d nodes, %d elements, %d clamped nodes at %s = %.3f mm\n', ...
    size(nodes,2),size(g.Mesh.Elements,2),numel(fixed),'X'+clampAxis-1,pos);
% Driving point: surface node farthest from the support plane.
sn = unique(surf.tri(:)); [~,k] = max(abs(x(sn)-pos)); tip = sn(k);

%% Solve each material
nm = size(mats,1); F = nan(nm,nModes); dbs = cell(nm,1); mass = zeros(nm,1);
for i = 1:nm
    c = struct('E',mats{i,2},'nu',mats{i,3},'rho',mats{i,4},'boundary',"clamped", ...
        'fixedFaces',[],'fixedNodes',fixed,'rangeHz',[0 0]);
    t = tic; db = vil.solveModes(g,c,MinModes=nModes,MeshInfo=mi);
    dbs{i} = db; mass(i) = db.totalMass;
    F(i,:) = db.frequencyHz(1:nModes);
    fprintf('%-32s f1 = %8.1f Hz  (%.1f s)\n',mats{i,1},F(i,1),toc(t));
end
spec = sqrt(cell2mat(mats(:,2))./cell2mat(mats(:,4)))/1e3;   % sqrt(E/rho), km/s
T = [table(string(mats(:,1)),mass*1e3,spec,'VariableNames',{'Material','Mass_g','SqrtEoverRho_kms'}), ...
     array2table(F,'VariableNames',"f"+(1:nModes)+"_Hz")];
disp(T); writetable(T,'materialSweep_results.csv');

%% Part: the STEP geometry with supports and the hit/sensor point
figure('Name','Part','Position',[80 80 700 600]);
patch('Faces',surf.tri,'Vertices',nodes.'*1e3,'FaceColor',[0.75 0.8 0.9], ...
    'EdgeColor',[0.3 0.3 0.3],'EdgeAlpha',0.25,'FaceLighting','gouraud'); hold on
plot3(nodes(1,fixed)*1e3,nodes(2,fixed)*1e3,nodes(3,fixed)*1e3,'.','Color',[0.85 0.2 0.1],'MarkerSize',8);
p = nodes(:,tip)*1e3; plot3(p(1),p(2),p(3),'kp','MarkerSize',16,'MarkerFaceColor','y');
d = dirHit(:)/norm(dirHit)*0.15*max(range(nodes,2))*1e3;
quiver3(p(1)+d(1),p(2)+d(2),p(3)+d(3),-d(1),-d(2),-d(3),0,'k','LineWidth',2,'MaxHeadSize',0.6);
axis equal vis3d; view(3); camlight headlight; grid on
xlabel('X (mm)'); ylabel('Y (mm)'); zlabel('Z (mm)');
[~,nm0,ext] = fileparts(file);
title(sprintf('%s%s  (%d clamped nodes in red, hammer + sensor at star)',nm0,ext,numel(fixed)),'Interpreter','none');

%% FRF overlay in dB (driving point at the tip)
fMax = 1.1*max(F(:,end)); f = linspace(1,fMax,8000);
figure('Name','Material sweep FRF','Position',[100 100 1100 500]); hold on
for i = 1:nm
    r = warning('off','vil:Truncation');
    H = vil.calculateFRF(dbs{i},{tip,dirHit},{tip,dirHit},f,mats{i,5}); warning(r);
    plot(f,20*log10(abs(H.accelerance)),'LineWidth',1.2, ...
        'DisplayName',sprintf('%s  (f_1 = %.0f Hz)',mats{i,1},F(i,1)));
end
set(gca,'XScale','log'); grid on; xlim([f(1) fMax]);
xlabel('Frequency (Hz)'); ylabel('Accelerance (dB re 1 m/s^2/N)');
title(sprintf('Driving-point FRF at node %d',tip)); legend(Location='eastoutside');

%% Natural frequencies: one horizontal bar group per material, sorted by f1
nb = min(4,nModes); [~,o] = sort(F(:,1));
figure('Name','Natural frequencies','Position',[120 120 1000 550]);
b = barh(categorical(string(mats(o,1)),string(mats(o,1))),F(o,1:nb),'grouped');
for j = 1:nb
    text(b(j).YEndPoints+0.01*max(F(:,nb)),b(j).XEndPoints,compose(' %.0f',F(o,j)), ...
        'VerticalAlignment','middle','FontSize',8);
end
xlabel('Natural frequency (Hz)'); grid on; xlim([0 1.15*max(F(:,nb))]);
legend("Mode "+(1:nb),Location='southeast');
title('Natural frequencies by material (lowest first)');
