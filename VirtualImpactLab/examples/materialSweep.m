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

%% FRF overlay (driving point at the tip) and frequency bar chart
fMax = 1.1*max(F(:,end)); f = linspace(1,fMax,8000);
figure('Name','Material sweep','Position',[100 100 1100 800]); tiledlayout(2,1);
nexttile; hold on
for i = 1:nm
    r = warning('off','vil:Truncation');
    H = vil.calculateFRF(dbs{i},{tip,dirHit},{tip,dirHit},f,mats{i,5}); warning(r);
    semilogy(f,abs(H.accelerance),'DisplayName',mats{i,1});
end
set(gca,'YScale','log','XScale','log'); grid on; xlim([f(1) fMax]);
xlabel('Frequency (Hz)'); ylabel('|Accelerance| (m/s^2/N)');
title(sprintf('Driving-point FRF at node %d',tip)); legend(Location='eastoutside');
nexttile; bar(categorical(string(mats(:,1)),string(mats(:,1))),F(:,1:min(4,nModes)));
set(gca,'YScale','log'); ylabel('Frequency (Hz)'); grid on
legend("Mode "+(1:min(4,nModes)),Location='eastoutside'); title('Natural frequencies');
